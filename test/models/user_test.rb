require 'test_helper'

class UserTest < ActiveSupport::TestCase
  test 'looks users up by id, email or username' do
    alice = users(:alice)

    assert_equal alice, User.lookup(alice.id.to_s)
    assert_equal alice, User.lookup(' ALICE@example.test ')
    assert_equal alice, User.lookup('alice')
    assert_nil User.lookup('')
    assert_nil User.lookup('nobody')
  end

  test 'needs an email or a username' do
    assert_not User.new.valid?
    assert_predicate User.new(username: 'x'), :valid?
  end

  test 'emails are unique regardless of case' do
    assert_not User.new(email: 'Alice@Example.test').valid?
  end

  test 'the local admin is one row' do
    user = User.local_admin('admin')

    assert_equal users(:local), user
    assert user.admin
    assert_equal user, User.local_admin('renamed')
    assert_equal 'renamed', user.reload.username
  end

  test 'deleting a user deletes their leases and keys' do
    alice = users(:alice)
    create_api_key(alice)
    alice.destroy!

    assert_not Lease.exists?(user_id: alice.id)
    assert_not ApiKey.exists?(user_id: alice.id)
  end

  test 'display name falls back' do
    assert_equal 'Alice', users(:alice).display_name
    assert_equal 'admin', users(:local).display_name
  end
end
