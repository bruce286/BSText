Pod::Spec.new do |spec|
  spec.name                  = 'BSText'
  spec.version               = '3.0.0'
  spec.platform              = :ios, '16.0'
  spec.ios.deployment_target = '16.0'
  spec.swift_version         = '6.0'
  spec.summary               = 'Modular high-performance asynchronous rich text framework for iOS'
  spec.homepage              = 'https://github.com/bruce286/BSText'
  spec.author                = { 'Geek Bruce' => 'a1049145827@hotmail.com' }
  spec.social_media_url      = 'https://a1049145827.github.io'
  spec.source                = { :git => 'https://github.com/bruce286/BSText.git', :tag => spec.version.to_s }
  spec.description           = 'Modular Swift 6 rich text rendering and editing framework for iOS inspired by YYText.'
  spec.requires_arc          = true
  spec.license               = { :type => 'MIT', :file => 'LICENSE' }
  spec.pod_target_xcconfig   = { 'OTHER_SWIFT_FLAGS' => '$(inherited) -package-name BSText' }
  spec.default_subspecs      = 'Core', 'Render', 'Editor', 'Compat'

  spec.subspec 'Core' do |s|
    s.source_files = 'Sources/BSTextCore/**/*.swift'
    s.frameworks   = 'CoreText', 'CoreGraphics'
    s.resource_bundles = {
      'BSTextPrivacy' => ['Sources/BSTextCore/PrivacyInfo.xcprivacy']
    }
  end

  spec.subspec 'Render' do |s|
    s.dependency 'BSText/Core'
    s.source_files = 'Sources/BSTextRender/**/*.swift'
    s.frameworks   = 'UIKit', 'QuartzCore', 'ImageIO'
  end

  spec.subspec 'Editor' do |s|
    s.dependency 'BSText/Core'
    s.dependency 'BSText/Render'
    s.source_files = 'Sources/BSTextEditor/**/*.swift'
    s.frameworks   = 'UIKit', 'UniformTypeIdentifiers'
  end

  spec.subspec 'SwiftUI' do |s|
    s.dependency 'BSText/Core'
    s.dependency 'BSText/Render'
    s.dependency 'BSText/Editor'
    s.source_files = 'Sources/BSTextSwiftUI/**/*.swift'
    s.frameworks   = 'SwiftUI'
  end

  spec.subspec 'YYImage' do |s|
    s.dependency 'BSText/Render'
    s.dependency 'YYImage'
    s.source_files = 'Sources/BSTextYYImage/**/*.swift'
  end

  spec.subspec 'Compat' do |s|
    s.dependency 'BSText/Core'
    s.dependency 'BSText/Render'
    s.dependency 'BSText/Editor'
    s.source_files = 'Sources/BSTextCompat/**/*.swift', 'Sources/BSTextCompat/include/**/*.h'
  end
end
