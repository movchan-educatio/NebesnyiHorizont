#!/usr/bin/env ruby
# Attach Swift directly to the exported iOS app. Never bundle a .storekit file.
require 'fileutils'
require 'xcodeproj'

path = File.expand_path(ARGV.fetch(0))
project = Xcodeproj::Project.open(path)
apps = project.targets.select { |t| t.product_type == 'com.apple.product-type.application' }
abort 'Expected one iOS app target' unless apps.size == 1
app = apps.first
source = File.expand_path('../ios/store', __dir__)
destination = File.join(File.dirname(path), 'SkyStore')
FileUtils.mkdir_p(destination)
group = project.main_group.find_subpath('SkyStore', true)
%w[SkyStore.swift StoreBootstrap.m].each do |file|
  FileUtils.cp(File.join(source, file), destination)
  ref = group.files.find { |f| f.path == "SkyStore/#{file}" } || group.new_file("SkyStore/#{file}")
  app.source_build_phase.add_file_reference(ref, true)
end
app.add_system_framework('StoreKit')
app.build_configurations.each do |config|
  config.build_settings['SWIFT_VERSION'] = '5.0'
  config.build_settings['ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES'] = 'YES'
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
end
attrs = project.root_object.attributes
attrs['TargetAttributes'] ||= {}
target = attrs['TargetAttributes'][app.uuid] ||= {}
target['SystemCapabilities'] ||= {}
target['SystemCapabilities']['com.apple.InAppPurchase'] = { 'enabled' => 1 }

if ARGV.include?('--local')
  # Project reference only. Enable explicitly in the local Run scheme.
  file = 'SkyHorizon.storekit'
  FileUtils.cp(File.join(source, file), destination)
  group.new_file("SkyStore/#{file}") unless group.files.any? { |f| f.path == "SkyStore/#{file}" }
end
project.save
puts "StoreKit 2 sources added to #{app.name}"
