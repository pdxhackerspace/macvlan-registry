#!/usr/bin/env ruby
# Pre-commit check: no value from a local .env file in a committed file.
#
#   ruby scripts/check-env-secrets.rb FILE...
#
# .env files are gitignored, so their values (passwords, tokens, database
# URLs) exist only on your machine. This fails if one of them turns up in a
# file being committed, naming the file, line and variable, never the value.
# .env.example holds dummy values and is never treated as real. Add
# "not-a-secret" to a line to allow it.

ALLOW = 'not-a-secret'.freeze
MIN_SECRET_LENGTH = 8 # shorter values match ordinary text too often
SKIP_DIRS = %w[.git node_modules tmp log vendor coverage].freeze

def unquote(value)
  quoted = value.length >= 2 && value[0] == value[-1] && %w[' "].include?(value[0])
  quoted ? value[1..-2] : value
end

def parse_env(path)
  File.readlines(path, chomp: true).each_with_object({}) do |line, values|
    line = line.strip
    next if line.empty? || line.start_with?('#') || !line.include?('=')

    key, value = line.delete_prefix('export ').split('=', 2)
    values[key.strip] = unquote(value.strip)
  end
end

files = Dir.glob('**/.env*', File::FNM_DOTMATCH).select do |path|
  File.file?(path) && !path.split('/').intersect?(SKIP_DIRS)
end
dummies = files.select { |path| path.end_with?('.example') }.flat_map { |path| parse_env(path).values }
secrets = files.reject { |path| path.end_with?('.example') }.each_with_object({}) do |path, found|
  parse_env(path).each do |key, value|
    found[value] = key if value.length >= MIN_SECRET_LENGTH && !dummies.include?(value)
  end
end
exit 0 if secrets.empty?

failed = false
ARGV.each do |name|
  next if File.basename(name).start_with?('.env') || !File.file?(name)

  File.foreach(name).with_index(1) do |line, number|
    next if line.include?(ALLOW)

    secrets.each do |value, key|
      next unless line.include?(value)

      puts "#{name}:#{number}: contains the value of #{key} from .env"
      failed = true
    end
  end
rescue ArgumentError
  next # binary file
end
puts 'Remove it (and rotate it if it was ever pushed).' if failed
exit(failed ? 1 : 0)
