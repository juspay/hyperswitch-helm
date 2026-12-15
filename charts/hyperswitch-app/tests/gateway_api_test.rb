# Run with: ruby charts/hyperswitch-app/tests/gateway_api_test.rb
require 'minitest/autorun'
require 'open3'
require 'yaml'
require 'tmpdir'
require 'fileutils'

class GatewayAPITest < Minitest::Test
  def setup
    @tmp = Dir.mktmpdir('hyperswitch-gateway-test')
    @chart = File.join(@tmp, 'chart')
    FileUtils.cp_r(File.expand_path('..', __dir__), @chart)
    # Exercise this chart without downloading unrelated dependency charts.
    chart_file = File.join(@chart, 'Chart.yaml')
    File.write(chart_file, File.read(chart_file).split(/^dependencies:/).first)
  end

  def teardown
    FileUtils.remove_entry(@tmp)
  end

  def render(overrides = {}, success: true)
    values = File.join(@tmp, 'overrides.yaml')
    File.write(values, overrides.to_yaml)
    out, err, status = Open3.capture3('helm', 'template', 'test', @chart, '-n', 'payments', '-f', values)
    if success
      assert status.success?, err
      YAML.load_stream(out).compact
    else
      refute status.success?
      err
    end
  end

  def gateway(create = true)
    { 'argoRollouts' => { 'enabled' => true, 'canary' => { 'trafficRouting' => {
      'istio' => { 'enabled' => false },
      'gatewayAPI' => { 'enabled' => true, 'httpRoute' => {
        'create' => create, 'parentRefs' => [{ 'name' => 'public' }]
      } }
    } } } }
  end

  def test_defaults_do_not_create_gateway_resources
    docs = render
    refute docs.any? { |d| %w[HTTPRoute Rollout].include?(d['kind']) }
    refute docs.any? { |d| d['kind'] == 'Service' && d['metadata']['name'].end_with?('-canary') }
  end

  def test_istio_keeps_subset_routing
    docs = render('argoRollouts' => { 'enabled' => true }, 'istio' => { 'enabled' => true })
    canary = docs.find { |d| d['kind'] == 'Rollout' }.dig('spec', 'strategy', 'canary')
    assert canary.dig('trafficRouting', 'istio', 'virtualService', 'name').end_with?('-vs')
    refute canary.key?('stableService')
    refute docs.any? { |d| d['kind'] == 'HTTPRoute' }
  end

  def test_gateway_wires_each_router_to_its_services
    values = gateway
    values['olap'] = { 'enabled' => true }
    values['paymentMethodModular'] = { 'enabled' => true }
    docs = render(values)
    rollouts = docs.select { |d| d['kind'] == 'Rollout' }
    assert_equal 3, rollouts.size
    rollouts.each do |rollout|
      canary = rollout.dig('spec', 'strategy', 'canary')
      plugin = canary.dig('trafficRouting', 'plugins', 'argoproj-labs/gatewayAPI')
      assert_equal 'payments', plugin['namespace']
      route = docs.find { |d| d['kind'] == 'HTTPRoute' && d['metadata']['name'] == plugin['httpRoute'] }
      assert route
      refs = route.dig('spec', 'rules', 0, 'backendRefs')
      assert_equal [canary['stableService'], canary['canaryService']], refs.map { |r| r['name'] }
      assert_equal [100, 0], refs.map { |r| r['weight'] }
      refs.each do |ref|
        service = docs.find { |d| d['kind'] == 'Service' && d['metadata']['name'] == ref['name'] }
        assert_equal rollout.dig('spec', 'selector', 'matchLabels'), service.dig('spec', 'selector')
        assert_equal 80, ref['port']
      end
    end
  end

  def test_external_route_and_service_override
    values = gateway(false)
    values['argoRollouts']['canary']['trafficRouting']['gatewayAPI']['httpRoute']['name'] = 'external-route'
    values['olap'] = { 'enabled' => true, 'argoRollouts' => { 'enabled' => false } }
    docs = render(values)
    refute docs.any? { |d| d['kind'] == 'HTTPRoute' }
    rollout = docs.find { |d| d['kind'] == 'Rollout' }
    assert_equal 'external-route', rollout.dig('spec', 'strategy', 'canary', 'trafficRouting', 'plugins', 'argoproj-labs/gatewayAPI', 'httpRoute')
    assert_equal 1, docs.count { |d| d['kind'] == 'Service' && d['metadata']['name'].end_with?('-canary') }
  end

  def test_invalid_provider_combination
    values = gateway
    values['argoRollouts']['canary']['trafficRouting']['istio']['enabled'] = true
    assert_includes render(values, success: false), 'cannot both be enabled'
  end

  def test_created_route_requires_gateway_parent
    values = gateway
    values['argoRollouts']['canary']['trafficRouting']['gatewayAPI']['httpRoute']['parentRefs'] = []
    assert_includes render(values, success: false), 'parentRefs must be set'
  end
end
