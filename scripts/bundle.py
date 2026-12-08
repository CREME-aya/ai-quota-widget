import pathlib
import plistlib
import sys

app, extension, build = map(pathlib.Path, sys.argv[1:])
common = {
    "CFBundleDevelopmentRegion": "ja",
    "CFBundleShortVersionString": "1.0.1",
    "CFBundleVersion": "2",
    "LSMinimumSystemVersion": "14.0",
    "NSAppTransportSecurity": {"NSAllowsLocalNetworking": True},
}
app_info = common | {
    "CFBundleIdentifier": "local.ayato.AIQuotaWidget",
    "CFBundleExecutable": "AIQuota",
    "CFBundleIconFile": "AppIcon",
    "CFBundleName": "AI残量",
    "CFBundleDisplayName": "AI残量",
    "CFBundlePackageType": "APPL",
    "NSPrincipalClass": "NSApplication",
    "NSHighResolutionCapable": True,
    "CFBundleURLTypes": [{"CFBundleURLName": "AI残量", "CFBundleURLSchemes": ["aiquota"]}],
}
extension_info = common | {
    "CFBundleIdentifier": "local.ayato.AIQuotaWidget.widget",
    "CFBundleExecutable": "AIQuotaWidget",
    "CFBundleName": "AI残量",
    "CFBundleDisplayName": "AI残量",
    "CFBundlePackageType": "XPC!",
    "NSExtension": {"NSExtensionPointIdentifier": "com.apple.widgetkit-extension"},
}
for target, info in [(app, app_info), (extension, extension_info)]:
    with (target / "Contents/Info.plist").open("wb") as output:
        plistlib.dump(info, output)
(app / "Contents/PkgInfo").write_bytes(b"APPL????")
