# frozen_string_literal: true

RSpec.describe "Template syntax" do
  template_files = Dir[File.join(TEMPLATE_ROOT, "**/*.rb")].reject { |f| f.include?("/spec/") }

  template_files.each do |file|
    relative = file.sub("#{TEMPLATE_ROOT}/", "")

    it "#{relative} has valid Ruby syntax" do
      result = `ruby -c #{file} 2>&1`
      expect(result.strip).to eq("Syntax OK"), "Syntax error in #{relative}:\n#{result}"
    end
  end
end
