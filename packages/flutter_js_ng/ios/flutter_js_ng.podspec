#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint flutter_js_ng.podspec' to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'flutter_js_ng'
  s.version          = '0.1.0'
  s.summary          = 'A JavaScript engine for Flutter: QuickJS on every platform, and JavaScriptCore on Apple too.'
  s.description      = <<-DESC
A JavaScript engine for Flutter. QuickJS is compiled into the app on every platform; on Apple, JavaScriptCore is there as well.
                       DESC
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }
  s.source           = { :path => '.' }
  # QuickJS is compiled in through the Classes/qjs_* wrappers, one per source in
  # ../cxx, each of which #includes its source by a path relative to itself.
  # CocoaPods only globs inside the pod root, so `../cxx/**` here would match
  # nothing; the wrappers keep one copy of the sources for every platform. The
  # exports land in
  # flutter_js_ng.framework, where DynamicLibrary.process() finds them.
  s.source_files = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '15.0'
  s.frameworks = 'JavaScriptCore'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    # Flutter.framework has no i386 slice.
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386',
    # quickjs-ng's own flags (its CMakeLists): C11 with GNU extensions,
    # _GNU_SOURCE, and -funsigned-char, because Apple's arm64 char is signed.
    # The C++ bridge gets the same flags, at C++17.
    'GCC_C_LANGUAGE_STANDARD' => 'gnu11',
    'OTHER_CFLAGS' => '$(inherited) -D_GNU_SOURCE -funsigned-char',
    'CLANG_CXX_LANGUAGE_STANDARD' => 'c++17',
    # Upstream builds without these warnings, which the Pods project turns on.
    # QuickJS trips them about 250 times a build, nearly all of them 64-to-32
    # conversions. The first two are off; the third lowers the uninitialised-
    # variable check from the Pods default (aggressive) to the plain one. They
    # cover the whole pod, our bridge included, so tool/quickjs/build_host_lib.sh
    # compiles the bridge on a Mac with -Werror=shorten-64-to-32 -Werror=comma:
    # a truncation in our own code fails check.sh.
    'GCC_WARN_64_TO_32_BIT_CONVERSION' => 'NO',
    'CLANG_WARN_COMMA' => 'NO',
    'GCC_WARN_UNINITIALIZED_AUTOS' => 'YES',
    # Xcode defines no NDEBUG, and with QuickJS's asserts live JS_FreeRuntime
    # aborts the app over one leaked object. The app's release-type
    # configurations are Release-* and Profile-* (ios/Podfile).
    'GCC_PREPROCESSOR_DEFINITIONS[config=Release*]' => '$(inherited) NDEBUG=1',
    'GCC_PREPROCESSOR_DEFINITIONS[config=Profile*]' => '$(inherited) NDEBUG=1',
  }
  s.swift_version = '5.0'
end
