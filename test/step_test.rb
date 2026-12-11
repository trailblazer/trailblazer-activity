require_relative "test_helper"

class StepTest < Minitest::Spec
  Step = Trailblazer::Activity::Step

  let(:my_exec_context) { T.def_steps(:a) }

  it "doesn't change {:lib_ctx}" do
    my_node = Trailblazer::Activity::Step.build(my_exec_context.method(:a))

    lib_ctx, _ = assert_run node: my_node, seq: [:a], terminus: Trailblazer::Activity::Right,
      a: 1 # something for {lib_ctx}

    assert_equal lib_ctx, {a: 1, target_ctx: {seq: [:a]}}
  end

  it "doesn't change the incoming signal when configured (does that mean {binary: false}???)" do
    # that would mean we want return_outer_signal and *not* return the signal from the step/provider.
  end

  it "allows, at compile-time, setting the {:exec_context} for the provider instance method" do
    my_node = Trailblazer::Activity::Step.build(:a, exec_context: my_exec_context) # This implies MergeToCircuitOptions.

    lib_ctx, flow_options, signal = assert_run node: my_node, seq: [:a], terminus: Trailblazer::Activity::Right,
      a: 1 # something for {lib_ctx}

    assert_equal lib_ctx, {a: 1, target_ctx: {seq: [:a]}}
  end

  it "uses lib_ctx[:target_ctx] as target_ctx and returns a binary signal" do
    my_node = Trailblazer::Activity::Step.build(:a, exec_context: my_exec_context)

    lib_ctx, flow_options, signal = assert_run node: my_node, seq: [:a],
      terminus: Trailblazer::Activity::Right

    lib_ctx, flow_options, signal = assert_run node: my_node, seq: [:a],
      target_ctx: {a: false, seq: []},
      terminus: Trailblazer::Activity::Left
  end

  it "can invoke callables" do
    my_node = Trailblazer::Activity::Step.build(my_exec_context.method(:a))

    lib_ctx, flow_options, signal = assert_run node: my_node, seq: [:a],
      circuit_options: {exec_context: my_exec_context, runner: Trailblazer::Circuit::Node::Runner},
      terminus: Trailblazer::Activity::Right

    lib_ctx, flow_options, signal = assert_run node: my_node, seq: [:a],
      circuit_options: {exec_context: my_exec_context, runner: Trailblazer::Circuit::Node::Runner},
      target_ctx: {seq: [], a: false},
      terminus: Trailblazer::Activity::Left
  end

  it "callable providers don't get Scoped" do
    skip "we currently set lib_ctx[:target_ctx] and hence need scoping :)"
    my_node = Trailblazer::Activity::Step.build(my_exec_context.method(:a))

    lib_ctx, flow_options, signal = assert_run node: my_node, seq: [:a],
      terminus: Trailblazer::Activity::Right

    assert_equal lib_ctx, {a: 1}
  end

  it "we set {requires_exec_context: true, exec_context: } for :symbol providers" do
    # :requires_exec_context for :instance_method.
    my_node = Trailblazer::Activity::Step.build(:a, exec_context: Object)
    assert_equal my_node.class, Trailblazer::Circuit::Node::Scoped
    assert_equal my_node.options, {requires_exec_context: true}
    assert_equal my_node.merge_to_lib_ctx, {exec_context: Object}
  end

  it "we don't set {:requires_exec_context} for callables" do
    my_node = Trailblazer::Activity::Step.build(my_exec_context.method(:a))
    assert_equal my_node.class, Trailblazer::Circuit::Node
    assert_equal my_node.options, {}
  end

  it "{binary: false} only returns value-on-signal" do
    my_exec_context = Class.new do
      def a(ctx, seq:, **)
        seq << :a

        {my_value: Hash} # this will be the returned "signal" (value-on-signal).
      end
    end.new

    my_node = Trailblazer::Activity::Step.build(:a, binary: false, exec_context: my_exec_context)

    lib_ctx, flow_options, signal = assert_run node: my_node, seq: [:a],
      terminus: {my_value: Hash}

    assert_equal lib_ctx, {target_ctx: {seq: [:a]}}
  end

  it "{binary: false} produces a 1-step node, no circuit (quite shitty test)" do
    my_node = Trailblazer::Activity::Step.build(:a, binary: false, exec_context: my_exec_context)
    # pp my_node
    assert_equal my_node.task, :a # not a Circuit.
  end

  it "we can return any signal. currently, the {is_signal?} step is added per default" do
    my_signal = Class.new(Trailblazer::Activity::Signal)

    my_provider = ->(ctx, signals:, **) do
      signals[1]
    end

    my_node = Trailblazer::Activity::Step.build(my_provider, binary: true)

    lib_ctx, flow_options, signal = assert_run node: my_node,
      terminus: my_signal,
      seq: nil,
      target_ctx: {signals: [0, my_signal, 2]}
  end

  def my_lib_interface_provider(lib_ctx, flow_options, signal, target_ctx:, **)
    lib_ctx = lib_ctx.merge(target_ctx: target_ctx.merge(original_signal: signal))

    return lib_ctx, flow_options, Object
  end

  it "the {:adapters} option allows using LibInterface adapter for the provider" do
    my_node = Trailblazer::Activity::Step.build(
      method(:my_lib_interface_provider),
      adapters: Trailblazer::Activity::Step::ADAPTERS_FOR_LIB,
      binary: false
    )

    lib_ctx, _ = assert_run node: my_node, seq: [], terminus: Object, signal: Module,
      expected_ctx_variables: {original_signal: Module}
  end

  it "the {:adapters} option allows using LibInterface::InstanceMethod adapter for the provider" do
    my_node = Trailblazer::Activity::Step.build(
      :my_lib_interface_provider,
      adapters: Trailblazer::Activity::Step::ADAPTERS_FOR_LIB,
      binary: false,
      exec_context: self
    )

    lib_ctx, _ = assert_run node: my_node, seq: [], terminus: Object, signal: Module,
      expected_ctx_variables: {original_signal: Module}
  end

  describe "LibInterface" do
    let(:my_exec_context) do
      Module.new do
        def self.a(lib_ctx, flow_options, signal, seq_in_lib_ctx:, **)
          lib_ctx = lib_ctx.merge(seq_in_lib_ctx: seq_in_lib_ctx + [:a])

          return lib_ctx, flow_options, signal
        end
      end
    end

    it "it accepts {:copy_from_outer_ctx} and {:copy_to_outer_ctx} when using {:exec_context} and scoping" do
      my_node = Trailblazer::Activity::Step.build(
        :a,
        adapters: Trailblazer::Activity::Step::ADAPTERS_FOR_LIB,
        binary: false,
        exec_context: my_exec_context,
        copy_from_outer_ctx: [:seq_in_lib_ctx],
        copy_to_outer_ctx: [:seq_in_lib_ctx]
      )

      lib_ctx, _ = assert_run node: my_node, seq: [], seq_in_lib_ctx: []
      assert_equal lib_ctx[:seq_in_lib_ctx], [:a]
    end

    it "{:copy_from_outer_ctx} can break if doesn't allow required variables" do
      my_node = Trailblazer::Activity::Step.build(
        :a,
        adapters: Trailblazer::Activity::Step::ADAPTERS_FOR_LIB,
        binary: false,
        exec_context: my_exec_context,
        copy_from_outer_ctx: [],
      )

      error = assert_raises ArgumentError do
        lib_ctx, _ = assert_run node: my_node, seq: [], seq_in_lib_ctx: []
      end

      assert_equal error.message, %(missing keyword: :seq_in_lib_ctx)
    end

    it "accepts {:copy_to_outer_ctx} when using {:exec_context}" do
      my_node = Trailblazer::Activity::Step.build(
        :a,
        adapters: Trailblazer::Activity::Step::ADAPTERS_FOR_LIB,
        binary: false,
        exec_context: my_exec_context,
        copy_from_outer_ctx: [:seq_in_lib_ctx],
        copy_to_outer_ctx: []
      )

      lib_ctx, _ = assert_run node: my_node, seq: [], seq_in_lib_ctx: []
    end
  end

  it "doesn't rely on {target_ctx} mutability and writes the {target_ctx} back to {lib_ctx}" do

  end
end


