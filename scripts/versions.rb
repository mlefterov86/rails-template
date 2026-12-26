# frozen_string_literal: true

# =============================================================================
# scripts/versions.rb — run by `make versions` in the bootstrap image
# =============================================================================
# Shows the latest releases next to the versions the template uses (decision D-016):
#   - runtimes in the bootstrap image (latest stable Ruby/Rails, latest Node.js LTS)
#   - service images in SERVICE_IMAGES (major tags)
#   - npm packages in NPM_VERSIONS ("^major.minor": newest release within the tested major)
# A new major is only reported: adopt it in rails_template.rb after testing a generated app.
# Sources: endoflife.date, rubygems.org, registry.npmjs.org.
# =============================================================================

require "json"
require "net/http"

TEMPLATE = File.read(File.join(__dir__, "..", "rails_template.rb"))

def literal(name)
  source = TEMPLATE[/^#{name} = (\{.*?^\}\.freeze)/m, 1] or abort("#{name} not found in rails_template.rb")
  eval(source) # rubocop:disable Security/Eval -- our own file, a plain Hash literal
end

def get_json(url)
  JSON.parse(Net::HTTP.get(URI(url)))
rescue StandardError => e
  warn "  ! #{url}: #{e.class}: #{e.message}"
  nil
end

def cycles(product) = get_json("https://endoflife.date/api/#{product}.json") || []

# "^19.3.1" -> "19.3.1" (note: String#delete("^~") would mean "delete everything except ~")
def bare(range) = range.sub(/\A[\^~]/, "")

# "^19.3.1" -> ["19"], "^0.5.7" -> ["0", "5"], "~6.0.3" -> ["6", "0"]: the part that must stay the same
def fixed_part(range)
  parts = bare(range).split(".")
  range.start_with?("~") || parts.first == "0" ? parts.first(2) : parts.first(1)
end

def status(range, latest)
  return "?" unless latest
  return "ok" if bare(range) == latest

  fixed = fixed_part(range)
  latest.split(".").first(fixed.size) == fixed ? "ok, newer within range (used by new apps)" : "NEW MAJOR -> test, then update"
end

rows = []
row = ->(name, current, latest, note) { rows << [name, current, latest || "?", note] }

# ── Runtimes (bootstrap image) ──────────────────────────────────────────────
ruby_latest  = cycles("ruby").first&.dig("latest")
node_lts     = cycles("nodejs").find { |c| c["lts"] }&.dig("latest")
rails_latest = get_json("https://rubygems.org/api/v1/versions/rails/latest.json")&.dig("version")
rails_now    = `rails -v`.split.last.to_s
node_now     = `node -v`.strip.delete("v")

row.("Ruby (bootstrap)", RUBY_VERSION, ruby_latest, RUBY_VERSION == ruby_latest ? "ok" : "refresh: ./new-app pulls it")
row.("Rails (bootstrap)", rails_now, rails_latest, rails_now == rails_latest ? "ok" : "refresh: ./new-app installs it")
row.("Node.js LTS (bootstrap)", node_now, node_lts, node_now == node_lts ? "ok" : "refresh: ./new-app pulls it")

# ── Services (major tags) ───────────────────────────────────────────────────
services = literal("SERVICE_IMAGES")
{ "PostgreSQL" => cycles("postgresql").first, "MySQL" => cycles("mysql").find { |c| c["lts"] },
  "Redis" => cycles("redis").first }.each do |name, cycle|
  tag = services.fetch(name).split(":").last.sub(/-alpine\z/, "")
  latest_cycle = cycle&.dig("cycle")
  note = if latest_cycle.nil? then "?"
         elsif latest_cycle.split(".").first == tag.split(".").first && (tag.count(".").zero? || latest_cycle == tag) then "ok"
         else "NEW MAJOR -> test, then update"
         end
  row.("#{name}#{name == "MySQL" ? " LTS" : ""} image", services.fetch(name), latest_cycle && "#{latest_cycle} (#{cycle["latest"]})", note)
end

# ── npm packages ────────────────────────────────────────────────────────────
npm = literal("NPM_VERSIONS")
latest_npm = npm.keys.map { |pkg| Thread.new { [pkg, get_json("https://registry.npmjs.org/#{pkg}/latest")&.dig("version")] } }
                .to_h(&:value)
npm.each { |pkg, range| row.("npm #{pkg}", range, latest_npm[pkg], status(range, latest_npm[pkg])) }

# ── Output ──────────────────────────────────────────────────────────────────
widths = (0..2).map { |i| ([["Component", "Template / image", "Latest"][i].size] + rows.map { |r| r[i].size }).max }
line = ->(cols) { cols.each_with_index.map { |c, i| i < 3 ? c.ljust(widths[i]) : c }.join("  ") }
puts line.(["Component", "Template / image", "Latest", "Status"])
puts line.(widths.map { |w| "-" * w } + ["------"])
rows.each { |r| puts line.(r) }

new_majors = rows.count { |r| r[3].start_with?("NEW MAJOR") }
puts
puts new_majors.zero? ? "No new majors." : "#{new_majors} new major(s): update rails_template.rb after testing a generated app."
