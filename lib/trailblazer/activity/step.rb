module Trailblazer
  class Activity
    module Step

      module Resolver # FIXME: move to {circuit}?
        module ValueOnSignal
          class Conditional < Circuit::Resolver::Conditional
            def fetch(signal)
              decider_signal, value = signal

              super(decider_signal, value)
            end
          end
        end
      end

      ADAPTERS_FOR_STEP = {
        instance_method: Circuit::Task::Adapter::StepInterface::InstanceMethod,
        callable: Circuit::Task::Adapter::StepInterface
      }

      ADAPTERS_FOR_LIB = {
        instance_method: Circuit::Task::Adapter::LibInterface::InstanceMethod,
        callable: Circuit::Task::Adapter::LibInterface
      }

      def self.build(provider, id: nil, binary: true, options: {}, dynamic_exec_context: false, adapters: ADAPTERS_FOR_STEP, **options_for_node)
        adapter, requires_exec_context =
          provider.is_a?(Symbol) ? [adapters.fetch(:instance_method), true] : [adapters.fetch(:callable)]

        if requires_exec_context
          if dynamic_exec_context # FIXME: test this flag
            # options, options_for_node =
            options = {dynamic_exec_context: true}
          else
            options, options_for_node = options_for_static(options, **options_for_node)
          end
        end

        pipe, adapter = build_circuit(provider, adapter, binary: binary) # TODO: only return array and let Builder() do the rest

        # Let the builder figure out whether we want a Node or a Node::Scoped (depending on :exec_context).
        Circuit::Builder.Node(
          pipe,
          adapter,
          options: options,
          **options_for_node
        )
      end

      # A "static" Step means we set the {:exec_context} at compile-time.
      def self.options_for_static(options, exec_context:, copy_to_outer_ctx: [:target_ctx], copy_from_outer_ctx: [:target_ctx], **options_for_node)
        options = options.merge(
          requires_exec_context: true # TODO: {static_exec_context: true}
        )

        options_for_node.merge!(
          copy_from_outer_ctx: copy_from_outer_ctx,
          copy_to_outer_ctx: copy_to_outer_ctx, # FIXME: test this variable!
          exec_context: exec_context, # this will always scope the node.
        )

        return options, options_for_node
      end

      # DISCUSS: if it's not binary, return a simple Node with one task, not a circuit!
      def self.build_circuit(provider, adapter, binary:) # DISCUSS: allow handing in {:my_signal_fixme} ?
        return provider, adapter unless binary # we don't need a circuit if we just want to invoke the provider

        steps = [
          # [:target_ctx_as_signal, Step.method(:target_ctx_as_signal), lib_interface, connections: Circuit::Resolver::Fixed.new(:invoke_provider)], # DISCUSS: the target_ctx related steps might be changed. They're currently the cleanest way to "configure" {invoke_provider}.
          [:invoke_provider, provider, adapter, connections: Circuit::Resolver::Fixed.new(:is_signal?)],

          # this step isn't necessary because a step, per definition, mutates the target_ctx. This is the
          # opposite of clean, but it's the API we introduced and that proved to be super handy.
          # [:unset_target_ctx, Step.method(:unset_target_ctx)], # write the mutated target_ctx back to where it came from originally.

          # DISCUSS: we could  make is_signal? configurable. That would, however, imply that the user has to decide upfront
          #          whether or not they're returning a signal instead of a booleanizable value.
          [:is_signal?, Step::Runtime.method(:is_signal?), connections: Resolver::ValueOnSignal::Conditional.new([false], :compute_binary_signal, nil)],
          [:compute_binary_signal, Step::Runtime.method(:compute_binary_signal), connections: Circuit::Resolver::Fixed.new(nil)],
        ]

        circuit = Circuit::Builder.Circuit(*steps)

        return circuit, Circuit::Processor
      end

      module Runtime
        module_function

        # DISCUSS: we got a special Resolver for {is_signal?} that can handle the
        #          combined signal.
        def is_signal?(lib_ctx, flow_options, value, **)
          if value.is_a?(Class) && value < (Activity::Signal)
            return lib_ctx, flow_options, [true, value] # FIXME: this output must be configured as a terminus.
          end

          return lib_ctx, flow_options, [false, value] # DISCUSS: false implies "we have to go to compute_binary_signal"
        end

        def compute_binary_signal(lib_ctx, flow_options, value, **)
          signal = value ? Trailblazer::Activity::Right : Trailblazer::Activity::Left

          return lib_ctx, flow_options, signal
        end
      end
    end # Step
  end
end
