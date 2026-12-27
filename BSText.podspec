Pod::Spec.new do |spec|
  spec.name                  = 'BSText'
  spec.version               = '2.0.0'
  spec.platform              = :ios, '13.0'
  spec.ios.deployment_target = '13.0'
  spec.swift_version         = '5.9'
  spec.summary               = 'The Swift Version of YYText'
  spec.homepage              = 'https://github.com/bruce286/BSText'
  spec.author                = { 'Geek Bruce' => 'a1049145827@hotmail.com' }
  spec.social_media_url      = 'https://a1049145827.github.io'
  spec.source                = { :git => 'https://github.com/bruce286/BSText.git', :tag => spec.version.to_s }
  spec.description           = 'High-performance asynchronous rich text framework for iOS inspired by YYText.'
  spec.requires_arc          = true
  spec.license               = { :type => 'MIT', :file => 'LICENSE' }
  spec.default_subspecs      = 'Core'

  spec.subspec 'Core' do |core|
    core.source_files = 'BSText/*.swift', 'BSText/Component/*.swift', 'BSText/String/*.swift', 'BSText/Utility/*.swift', 'BSText/DSL/*.swift', 'BSText/*.h'
    core.frameworks   = 'UIKit', 'CoreText', 'CoreGraphics', 'ImageIO', 'Accelerate', 'CoreImage', 'QuartzCore'
    core.resource_bundles = {
      'BSTextPrivacy' => ['BSText/PrivacyInfo.xcprivacy']
    }
  end

  spec.subspec 'SwiftUI' do |swiftui|
    swiftui.dependency 'BSText/Core'
    swiftui.source_files = 'BSText/SwiftUI/*.swift'
    swiftui.frameworks   = 'SwiftUI'
  end

  spec.subspec 'YYImage' do |yyimage|
    yyimage.dependency 'BSText/Core'
    yyimage.dependency 'YYImage'
    yyimage.source_files = 'BSText/Adapters/BSTextYYImageLoader.swift'
  end
end
