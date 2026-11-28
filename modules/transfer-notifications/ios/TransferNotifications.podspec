Pod::Spec.new do |s|
  s.name           = 'TransferNotifications'
  s.version        = '1.0.0'
  s.summary        = 'Asks for the payee and amount of a possible bank transfer from a notification.'
  s.author         = 'Spentry'
  s.homepage       = 'https://example.invalid/spentry'
  s.license        = 'UNLICENSED'
  s.platforms      = { :ios => '16.4' }
  s.swift_version  = '5.9'
  s.source         = { git: '' }
  s.static_framework = true

  s.dependency 'ExpoModulesCore'

  s.source_files = '**/*.swift'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'SWIFT_COMPILATION_MODE' => 'wholemodule'
  }
end
