Pod::Spec.new do |s|
  s.name             = 'device_levels'
  s.version          = '0.1.0'
  s.summary          = "The device's media volume and screen brightness, for the player's swipes."
  s.homepage         = 'https://github.com/akashdh11/skystream'
  s.license          = { :file => '../LICENSE' }
  s.author           = 'SkyStream'
  s.source           = { :path => '.' }
  s.source_files     = 'device_levels/Sources/device_levels/**/*.swift'
  s.dependency 'Flutter'
  s.platform = :ios, '15.0'

  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end
