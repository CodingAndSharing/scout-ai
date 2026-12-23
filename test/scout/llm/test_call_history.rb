require 'test/unit'
require 'scout/llm/chat'

class TestCallHistory < Test::Unit::TestCase
  def setup
    @received = []
    handler = proc do |_, args|
      @received << args.keys.map(&:to_s)
      args['items'].clear
      'done'
    end
    @tools = {'lookup' => [handler, nil]}
  end

  def call(id, extra = {})
    {'id' => id, 'name' => 'lookup', 'arguments' => {'items' => ['x']}.merge(extra)}
  end

  def persisted(messages)
    Chat.tool_calls(Chat.parse(Chat.print(messages)))
  end

  def test_direct_call_snapshots_before_mutation
    messages = LLM.process_calls(@tools, [call('a', 'principle' => 'check')],
                                 annotations: {'lookup' => ['principle']})
    assert_equal [%w[items]], @received
    assert_equal call('a', 'principle' => 'check')['arguments'], persisted(messages).first[:arguments]
  end

  def test_staged_calls_preserve_supplied_empty_and_absent_annotations
    originals = [call('a', 'principle' => 'check'), call('b', 'principle' => ''), call('c')]
    messages = LLM.process_calls(@tools, %w[a b c].map { |id| call(id) }, history_calls: originals)
    assert_equal [%w[items]] * 3, @received
    records = persisted(messages)
    assert_equal originals.map { |c| c['arguments'] }, records.map { |c| c[:arguments] }
    assert_equal %w[a b c], records.map { |c| c[:output_info]['id'] }
    assert_equal ['done'] * 3, records.map { |c| c[:output] }
  end

  def test_reject_entire_mismatched_batch_before_dispatch
    calls = [call('a'), call('b')]
    [[call('a')], [call('a'), call('z')], [call('a'), call('b').merge('name' => 'other')]].each do |bad|
      assert_raise(ArgumentError) { LLM.process_calls(@tools, calls, history_calls: bad) }
    end
    assert_empty @received
  end
end
