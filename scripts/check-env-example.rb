#!/usr/bin/env ruby
# Fails if the app reads an environment variable that .env.example does not
# list. Finds ENV['X'], ENV.fetch('X') and ENV.key?('X') in app/, config/ and
# lib/. A commented-out line ("# X=...") counts, for optional variables.
#
#   ruby scripts/check-env-example.rb [PROJECT_DIR]
#
# .env.example may list more than the app reads: variables for compose
# services (POSTGRES_PASSWORD) and tools.

root = File.expand_path(ARGV[0] || File.join(__dir__, '..'))
example = File.join(root, '.env.example')

# Set by Rails, Bundler, Docker or CI rather than by whoever deploys the app.
IGNORED = %w[RAILS_ENV SECRET_KEY_BASE_DUMMY CI PIDFILE PARALLEL_WORKERS BUNDLE_GEMFILE].freeze
PATTERN = /ENV(?:\[|\.fetch\(|\.key\?\()\s*['"]([A-Z][A-Z0-9_]*)['"]/

read = Dir.glob(File.join(root, '{app,config,lib}', '**', '*.{rb,erb,yml}')).flat_map do |path|
  File.read(path).scan(PATTERN).flatten
end.uniq

listed = if File.exist?(example)
           File.readlines(example).filter_map do |l|
             l[/\A[#\s]*(?:export\s+)?([A-Z][A-Z0-9_]*)=/, 1]
           end
         else
           []
         end
missing = (read - listed - IGNORED).sort

missing.each { |name| puts "#{example}: no line for #{name}, which the app reads" }
puts 'Add each with a dummy value and a comment; see docs/configuration.md.' if missing.any?
exit(missing.empty? ? 0 : 1)
