#!/usr/bin/env ruby
# Idempotently configures ios/Runner.xcodeproj on macOS CI before `flutter build ios`:
# 1. Adds custom ceramic notification WAVs (tempo_chime.wav, tempo_marimba.wav, tempo_bell.wav)
#    to Runner's Copy Bundle Resources phase.
# 2. Adds shared DotaroActivityAttributes.swift + DotaroSharedStore.swift to Runner.
# 3. Assigns App Group entitlements to Runner and DotaroLiveActivityExtension.
# 4. Optionally adds the unified SwiftUI Dynamic Island + Home/Lock Screen WidgetKit
#    extension target (DotaroLiveActivityExtension) ordered BEFORE Thin Binary!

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

# 2. Add Runner entitlements (App Group for SideStore/iOS widgets)
if File.exist?(File.expand_path('../Runner/Runner.entitlements', __dir__))
  runner_group.files.find { |f| f.path == 'Runner.entitlements' } ||
    runner_group.new_file('Runner.entitlements')
  runner_target.build_configurations.each do |config|
    config.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements'
  end
end

# 2b. Add native Focus Audio Engine & Siri App Intents to Runner target
%w[DotaroAudioEngine.swift DotaroAppIntents.swift].each do |swift_file|
  full_path = File.expand_path("../Runner/#{swift_file}", __dir__)
  next unless File.exist?(full_path)

  ref = runner_group.files.find { |f| f.path == swift_file } || runner_group.new_file(swift_file)
  unless runner_target.source_build_phase.files_references.include?(ref)
    runner_target.source_build_phase.add_file_reference(ref)
  end
end

# 3. Register shared & WidgetKit Swift sources
live_group = project.main_group.find_subpath('DotaroLiveActivity', true)
live_group.set_source_tree('<group>')
live_group.set_path('DotaroLiveActivity')

attr_ref = live_group.files.find { |f| f.path == 'DotaroActivityAttributes.swift' } ||
           live_group.new_file('DotaroActivityAttributes.swift')
store_ref = live_group.files.find { |f| f.path == 'DotaroSharedStore.swift' } ||
            live_group.new_file('DotaroSharedStore.swift')
widget_ref = live_group.files.find { |f| f.path == 'DotaroLiveActivityWidget.swift' } ||
             live_group.new_file('DotaroLiveActivityWidget.swift')
home_lock_ref = live_group.files.find { |f| f.path == 'DotaroHomeAndLockWidgets.swift' } ||
                live_group.new_file('DotaroHomeAndLockWidgets.swift')
live_group.files.find { |f| f.path == 'Info.plist' } || live_group.new_file('Info.plist')
live_group.files.find { |f| f.path == 'DotaroLiveActivityExtension.entitlements' } ||
  live_group.new_file('DotaroLiveActivityExtension.entitlements')

[attr_ref, store_ref].each do |ref|
  unless runner_target.source_build_phase.files_references.include?(ref)
    runner_target.source_build_phase.add_file_reference(ref)
  end
end

# 4. Add unified Dynamic Island + Home/Lock Screen WidgetKit Extension target
include_island = ENV.fetch('INCLUDE_DYNAMIC_ISLAND', 'true') == 'true'
ext_name = 'DotaroLiveActivityExtension'

if include_island && !project.targets.any? { |t| t.name == ext_name }
  ext_target = project.new_target(:app_extension, ext_name, :ios, '16.2')
  [attr_ref, store_ref, widget_ref, home_lock_ref].each do |ref|
    ext_target.source_build_phase.add_file_reference(ref)
  end

  ext_target.build_configurations.each do |config|
    s = config.build_settings
    s['PRODUCT_BUNDLE_IDENTIFIER'] = 'app.dotaro.dotaro.LiveActivity'
    s['PRODUCT_NAME'] = '$(TARGET_NAME)'
    s['INFOPLIST_FILE'] = 'DotaroLiveActivity/Info.plist'
    s['CODE_SIGN_ENTITLEMENTS'] = 'DotaroLiveActivity/DotaroLiveActivityExtension.entitlements'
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

  # Xcode 15/16 requires Embed Foundation Extensions BEFORE Flutter's "Thin Binary"
  thin_idx = runner_target.build_phases.index { |p| p.respond_to?(:name) && p.name == 'Thin Binary' }
  if thin_idx
    runner_target.build_phases.delete(embed_phase)
    runner_target.build_phases.insert(thin_idx, embed_phase)
  end
end

project.save
puts "Configured ios/Runner.xcodeproj cleanly (WAVs + Home/Lock Widgets + Dynamic Island=#{include_island})."
