# Signed-in sessions last at most 12 hours.
Rails.application.config.session_store :cookie_store, key: '_macvlan_registry_session', expire_after: 12.hours,
                                                      same_site: :lax
