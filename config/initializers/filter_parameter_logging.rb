# Keep secrets and personal details out of the log. Partial matches: :token
# also filters :token_digest, :passw filters :password.
Rails.application.config.filter_parameters += %i[passw email secret token _key crypt salt certificate otp]
