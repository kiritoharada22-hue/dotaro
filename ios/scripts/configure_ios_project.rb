#!/usr/bin/env ruby
# Idempotently configures ios/Runner.xcodeproj on macOS CI before `flutter build ios`:
# 1. Adds custom ceramic notification WAVs (tempo_chime.wav, tempo_marimba.wav, tempo_bell.wav)
#    to Runner's Copy Bundle Resources phase.
# 2. Adds shared DotaroActivityAttributes.swift to Runner's Compile Sources phase.
# 3. Optionally adds the native SwiftUI Dynamic Island WidgetKit extension target
#    (DotaroLiveActivityExtension) and embeds it in Runner.app/PlugIns (SideStore compatible!).

require 'xcodeproj'

project_path = File.expand_path('../Runner.xcodeproj', __dir__)
project = Xcodeproj::Project.open(project_path)

runner_target = project.targets.find { |t| t.name == 'Runner' }
raise 'Runner target not found' unless runner_target

runner_group = project.main_group.find_subpath('Runner', true)

# 1. Add bundled ceramic WAV notification sounds to Runner resources
%w[tempo_chime.wav tempo_marimba.wav tempo_bell.wav].each do |wav|
  wav_file = File.expand_path("../Runner/#{wav}", __dir__)
  next unless File.exist?(wav_file)

  file_ref = runner_group.files.find { |f| f.path == wav } || runner_group.new_file(wav)
  unless runner_target.resources_build_phase.files_references.include?(file_ref)
    runner_target.resources_build_phase.add_file_reference(file_ref)
  end
end

# 2. Add shared DotaroActivityAttributes.swift to Runner Compile Sources
live_group = project.main_group.find_subpath('DotaroLiveActivity', true)
live_group.set_source_tree('<group>')
live_group.set_path('DotaroLiveActivity')

attr_ref = live_group.files.find { |f| f.path == 'DotaroActivityAttributes.swift' } ||
           live_group.new_file('DotaroActivityAttributes.swift')
widget_ref = live_group.files.find { |f| f.path == 'DotaroLiveActivityWidget.swift' } ||
             live_group.new_file('DotaroLiveActivityWidget.swift')
plist_ref = live_group.files.find { |f| f.path == 'Info.plist' } ||
            live_group.new_file('Info.plist')

unless runner_target.source_build_phase.files_references.include?(attr_ref)
  runner_target.source_build_phase.add_file_reference(attr_ref)
end

# 3. Add Dynamic Island WidgetKit Extension target (unless explicitly disabled)
include_island = ENV.fetch('INCLUDE_DYNAMIC_ISLAND', 'true') == 'true'
ext_name = 'DotaroLiveActivityExtension'

if include_island && !project.targets.any? { |t| t.name == ext_name }
  ext_target = project.new_target(:app_extension, ext_name, :ios, '16.2')
  ext_target.source_build_phase.add_file_reference(attr_ref)
  ext_target.source_build_phase.add_file_reference(widget_ref)

  ext_target.build_configurations.each do |config|
    s = config.build_settings
    s['PRODUCT_BUNDLE_IDENTIFIER'] = 'app.dotaro.dotaro.LiveActivity'
    s['PRODUCT_NAME'] = '$(TARGET_NAME)'
    s['INFOPLIST_FILE'] = 'DotaroLiveActivity/Info.plist'
    s['IPHONEOS_DEPLOYMENT_TARGET'] = '16.2'
    s['SWIFT_VERSION'] = '5.0'
    s['TARGETED_DEVICE_FAMILY'] = '1,2'
    s['SKIP_INSTALL'] = 'YES'
    s['GENERATE_INFOPLIST_FILE'] = 'NO'
    s['CURRENT_PROJECT_VERSION'] = '1'
    s['MARKETING_VERSION'] = '1.0.0'
    s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
    s['ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES'] = 'NO'
    s['CODE_SIGN_STYLE'] = 'Automatic'
    if ENV['NO_CODESIGN'] == 'true'
      s['CODE_SIGNING_ALLOWED'] = 'NO'
      s['CODE_SIGNING_REQUIRED'] = 'NO'
      s['CODE_SIGN_IDENTITY'] = ''
      s['DEVELOPMENT_TEAM'] = ''
    end
    s['LD_RUNPATH_SEARCH_PATHS'] = [
      '$(inherited)',
      '@executable_path/Frameworks',
      '@executable_path/../../Frameworks'
    ]
  end

  runner_target.add_dependency(ext_target)

  embed_phase = runner_target.copy_files_build_phases.find { |p| p.name == 'Embed Foundation Extensions' } ||
                runner_target.new_copy_files_build_phase('Embed Foundation Extensions')
  embed_phase.symbol_dst_subfolder_spec = :plug_ins
  build_file = embed_phase.add_file_reference(ext_target.product_reference)
  build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

  # Xcode 15/16 requires Embed Foundation Extensions to execute BEFORE Flutter's
  # "Thin Binary" script phase to avoid a Runner build dependency cycle.
  thin_idx = runner_target.build_phases.index { |p| p.respond_to?(:name) && p.name == 'Thin Binary' }
  if thin_idx
    runner_target.build_phases.delete(embed_phase)
    runner_target.build_phases.insert(thin_idx, embed_phase)
  end
end

project.save
puts "Configured ios/Runner.xcodeproj cleanly (WAVs + Dynamic Island=#{include_island})."
