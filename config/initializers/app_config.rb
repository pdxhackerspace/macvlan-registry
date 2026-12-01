# Read and validate the environment at boot, so a bad setting stops the app
# with a message naming the variable instead of failing on the first request.
# Asset precompilation in the image build runs without any configuration.
AppConfig.current unless ENV['SECRET_KEY_BASE_DUMMY']
