require 'test_helper'

class FromOidcTest < ActiveSupport::TestCase
  def auth(uid:, email:, groups: [], username: 'someone')
    OmniAuth::AuthHash.new(uid: uid, info: { email: email, name: 'Some One' },
                           extra: { raw_info: { preferred_username: username, groups: groups } })
  end

  def call(auth) = Users::FromOidc.call(auth, admin_group: 'macvlan-admins')

  test 'creates a user at first sign-in' do
    user = call(auth(uid: 'new-sub', email: 'New@Example.test'))

    assert_equal 'new@example.test', user.email
    assert_equal 'someone', user.username
    assert_not user.admin
    assert user.last_login_at
  end

  test 'admin comes from the group claim, every time' do
    alice = users(:alice)

    assert call(auth(uid: alice.oidc_sub, email: alice.email, groups: ['macvlan-admins'])).admin
    assert_not call(auth(uid: alice.oidc_sub, email: alice.email, groups: ['other'])).admin
  end

  test 'no admin group means no OIDC admins' do
    user = Users::FromOidc.call(auth(uid: 'x', email: 'x@example.test', groups: ['macvlan-admins']), admin_group: nil)

    assert_not user.admin
  end

  test 'links a user created before they signed in, by email' do
    pending_user = User.create!(email: 'member@example.test')

    assert_equal pending_user, call(auth(uid: 'member-sub', email: 'member@example.test'))
    assert_equal 'member-sub', pending_user.reload.oidc_sub
  end

  test 'does not take over an account already linked to another subject' do
    assert_raises(Users::FromOidc::Error) { call(auth(uid: 'other-sub', email: users(:alice).email)) }
  end

  test 'refuses a sign-in with no subject' do
    assert_raises(Users::FromOidc::Error) { call(auth(uid: '', email: 'x@example.test')) }
  end
end
