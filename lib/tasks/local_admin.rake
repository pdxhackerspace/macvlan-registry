namespace :local_admin do
  desc 'Print a LOCAL_ADMIN_PASSWORD_HASH line for .env (prompts for the password)'
  task hash: :environment do
    require 'bcrypt'
    require 'io/console'

    password = if $stdin.tty?
                 $stdout.print 'Password: '
                 $stdin.noecho(&:gets).to_s.chomp.tap { $stdout.puts }
               else
                 $stdin.gets.to_s.chomp
               end
    abort 'Use at least 12 characters.' if password.length < 12

    # Single quotes keep Docker Compose and dotenv from reading the $ signs as variables.
    $stdout.puts "LOCAL_ADMIN_PASSWORD_HASH='#{BCrypt::Password.create(password)}'"
  end
end
