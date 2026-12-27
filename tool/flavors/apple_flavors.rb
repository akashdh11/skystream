# ruby tool/flavors/apple_flavors.rb ios|macos — renames Debug/Profile/Release to <mode>-production, adds
# <mode>-preview copies on the project and every target, and sets the plan 1A-9 table. The renames and copies happen
# once; every other step sets a value, so a re-run is a no-op and a step added later reaches a migrated project.
require 'xcodeproj'
platform = ARGV.fetch(0)
project = Xcodeproj::Project.open("#{platform}/Runner.xcodeproj")
configs_dir = platform == 'ios' ? 'Flutter' : 'Runner/Configs'
configs_group = project.main_group.find_subpath(configs_dir, false)
# A new reference is made from the file's real path, so that it is stored relative to the group's own folder. iOS's
# Flutter group has no path of its own, so its files are stored as Flutter/<name>, beside Debug.xcconfig.
file = lambda do |name|
  real = File.expand_path("#{platform}/#{configs_dir}/#{name}")
  configs_group.files.find { |f| f.real_path.to_s == real } ||
    configs_group.new_reference(real).tap { |ref| ref.name = name unless ref.path == name }
end
unless project.build_configurations.any? { |c| c.name == 'Release-production' }
  lists = [project.build_configuration_list] + project.targets.map(&:build_configuration_list)
  lists.each do |list|
    %w[Debug Profile Release].each do |mode|
      base = list.build_configurations.find { |c| c.name == mode }
      copy = project.new(Xcodeproj::Project::Object::XCBuildConfiguration)
      copy.name = "#{mode}-preview"
      copy.build_settings = Marshal.load(Marshal.dump(base.build_settings))
      copy.base_configuration_reference = base.base_configuration_reference
      list.build_configurations << copy
      base.name = "#{mode}-production"
    end
    list.default_configuration_name = 'Release-production'
  end
end
runner = project.targets.find { |t| t.name == 'Runner' }
runner.build_configurations.each do |c|
  mode, flavor = c.name.split('-')
  if platform == 'ios'
    c.base_configuration_reference = file.("#{mode}-#{flavor}.xcconfig")
    c.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = flavor == 'preview' ? 'dev.akash.skystream.preview' : 'dev.akash.skystream'
    c.build_settings['APP_DISPLAY_NAME'] = flavor == 'preview' ? 'SkyStream Preview' : 'SkyStream'
  elsif flavor == 'preview'
    c.base_configuration_reference = file.('AppInfo-preview.xcconfig')
  end
end
if platform == 'macos'
  project.build_configurations.each { |c| c.base_configuration_reference = file.("#{c.name}.xcconfig") }
  # RunnerTests runs inside the app its configuration builds (BUNDLE_LOADER is $(TEST_HOST)), and the preview app is
  # SkyStream Preview.app. Production's host stays as it was.
  tests = project.targets.find { |t| t.name == 'RunnerTests' }
  tests.build_configurations.select { |c| c.name.end_with?('-preview') }.each do |c|
    c.build_settings['TEST_HOST'] = '$(BUILT_PRODUCTS_DIR)/SkyStream Preview.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/SkyStream Preview'
  end
end
# The unflavored configurations' CocoaPods xcconfigs go with them. `pod install` adds the flavored ones and bases
# RunnerTests on them, but would leave these listed in the Pods group, missing.
project.files.select { |f| f.path =~ /Pods-Runner(Tests)?\.(debug|profile|release)\.xcconfig\z/ }.each(&:remove_from_project)
project.save
