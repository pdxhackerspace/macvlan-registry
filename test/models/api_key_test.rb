require 'test_helper'

class ApiKeyTest < ActiveSupport::TestCase
  test 'keeps only a digest of the token' do
    key = create_api_key(users(:alice))

    assert_match(/\Amvr_\w{40}\z/, key.token)
    assert_equal ApiKey.digest(key.token), key.token_digest
    assert key.token.start_with?(key.token_prefix)
    assert_nil ApiKey.find(key.id).token
  end

  test 'authenticates usable keys only' do
    key = create_api_key(users(:alice))

    assert_equal key, ApiKey.authenticate(key.token)
    assert_nil ApiKey.authenticate('mvr_wrong')
    assert_nil ApiKey.authenticate('')
    assert_nil ApiKey.authenticate(key.token_digest)
    key.revoke!

    assert_nil ApiKey.authenticate(key.token)
    assert_equal 'revoked', key.state
  end

  test 'expired keys do not authenticate' do
    key = create_api_key(users(:alice), expires_at: 1.hour.from_now)
    travel 2.hours do
      assert_nil ApiKey.authenticate(key.token)
      assert_equal 'expired', key.state
    end
  end

  test 'records last use at most once a minute' do
    key = create_api_key(users(:alice))
    ApiKey.authenticate(key.token)
    first = key.reload.last_used_at

    assert first
    ApiKey.authenticate(key.token)

    assert_equal first, key.reload.last_used_at
  end

  test 'an expiry must be in the future' do
    key = users(:alice).api_keys.new(name: 'x', expires_at: 1.day.ago)

    assert_not key.valid?
  end
end
