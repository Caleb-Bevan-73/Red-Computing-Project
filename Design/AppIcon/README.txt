RED COMPUTING — APP ICON ARTWORK
2026-12-06

Status
The existing iPhone/iPad asset-catalog icon now has refined default, dark and tinted PNG artwork. A genuine layered Icon Composer document has NOT been created. Native Composer launches but no document window appears after New, and desktop capture fails in this environment. Do not rename a PNG/SVG to .icon. Follow MANUAL_COMPOSER_STEPS.txt to finish layered/clear appearance integration on a working graphical desktop.

App scope
Xcode 27.2 (27B52), Icon Composer/ictool 27.2 build143. Xcode target-settings query confirms iPhone/iPad, minimum iOS27.2, supported platforms iphoneos/iphonesimulator, device families1/2; Mac Catalyst, Designed for Mac and Designed for Vision disabled. Mac/Watch/TV/Vision files are artwork preparation only, outside app resources. No executable support, targets, extensions, distribution compatibility, dependencies, app appearance switch or architecture was added. Existing unused Mac icon wells were preserved.

What changed and why
Retained original red tower, right front panel, left window, three-quarter perspective and feet. Reduced microtexture, perforations and red glow. Gray/silver internals separate from red case and dark window in color and grayscale. Front controls retain actual forms: circular power button, two USB-A sockets, one USB-C socket, one audio jack. A generic downdraft air cooler sits over the concealed CPU on the motherboard, two RAM modules sit toward the front/right, GPU runs horizontally below and mounts at the rear/left; its power cable routes toward the lower PSU compartment. A partial lower shroud/vented compartment represents the PSU area; not an exposed invented motherboard component. This is illustrative hardware, not a blueprint or a verified purchasable component combination. Tiny connector contacts and exact wiring are deliberately omitted.

Manufacturer references
CORSAIR's original4000D/4000D AIRFLOW manual and product page informed front I/O, conventional motherboard/GPU/PSU zones and side-window case layout. The rendered case is generic and carries no manufacturer marks. No third-party photo was bundled.
https://assets.corsair.com/image/upload/v1684779868/corsairmedia/sys_master/productcontent/WW_4000D_4000D_Airflow_QSG_AB.pdf
https://www.corsair.com/ww/en/p/pc-cases/cc-9011200-ww/40
https://support.fractal-design.com/support/solutions/articles/4000189455-north
Manufacturer product/support pages were opened. Direct web PDF/image opening failed; local manufacturer image download succeeded and the actual supplied rear case/cable-routing/PSU/motherboard-back images and a populated side-window gaming desktop image were visually inspected. PDF download timed out at30seconds and its incomplete bytes were not treated as a read manual. Product illustrations remain references for later engineering-detail review. Inspiration is not a claim this exact illustrated case is a4000D. Noctua's official NH-L9a-AM5 specifications/features additionally verify the physical low-profile fan-over-heatsink concept (not an assertion the illustrated cooler is that product): https://www.noctua.at/en/products/nh-l9a-am5/features .

Files
Original/RedComputingIcon.png + Contents.json — exact original preserved for reversal.
Source/Tower-Refined-Generated.png — unmodified selected imagegen output,1254-square RGBA. Two reference-guided generation/edit passes used built-in imagegen, not CLI/API fallback. Prompts saved in GenerationPrompts.txt. No claim of vector generation or manual component-by-component painting.
Source/Tower-Master-1024.png — registered transparent sRGB foreground.
Source/Tower-Mono-Foreground-1024.png — grayscale-tone foreground with alpha, for Composer mono preparation.
Source/Tower-Layered.svg — genuinely editable raster-backed SVG: embedded master and independently editable case/window clipping/mask paths. NOT fully traced vectors and NOT an Icon Composer document.
Source/Layers/01-Interior.png,02-Red-Case.png — registered PNG layers sharing1024canvas. Case has an actual window opening; interior contains actual window/component content, not another complete opaque icon. Interior extends a little underneath case to avoid raster seams. Matching -Mono layers preserve geometry with a stronger grayscale hierarchy. Port/button artwork stays with case because a separate rectangular patch would create an artificial extra surface. More layers are not inherently better.
Source/PrepareExports.swift — offline asset-preparation utility, never in the app target. Run from this workspace: swift Design/AppIcon/Source/PrepareExports.swift . Uses ImageIO/CoreGraphics/AppKit for deterministic alpha cleanup, masks, resizing, color management, exports and labeled preview sheets. Generated artwork supplies all computer imagery. Disconnected alpha flecks are removed by largest-component cleanup with antialias perimeter; no computer parts are synthesized by the script. Frame scales to880/1024 with72px canvas offsets, yielding subject about72% of icon height. Embedded source and mask paths remain editable.
Exports/RedComputing-Default-1024.png — opaque RGB/sRGB full square, near-white background (0.975gray), no baked mask.
Exports/RedComputing-Dark-1024.png — transparent sRGB foreground; system supplies dark background per Apple catalog guidance.
Exports/RedComputing-Tinted-1024.png — true Gray Gamma2.2 grayscale, opaque black background. Red case is deliberately lifted to a pale/mid gray; window, silver RAM/GPU/cooler and graphite retain separate tones. System selects tint; no in-app picker.
Exports/PlatformPreparation/ — unmasked backgrounds and two foreground layers for Mac1024square, Watch1088square, Vision1024square and TV800×480landscape. Watch/Vision content is inset for circular crop; TV preserves aspect with broad margins for motion. No .imagestack/.lsr/.xlsr or new targets were fabricated.
Previews/Before-After.png — large and60px comparison.
Previews/Small-Sizes.png —29,40,60,76,80px study; 1pixel per point for comparison, not a screenshot of any specific device/density.
Previews/Tint-Wallpaper-Studies.png — red/blue/green/purple/neutral on light/dark surrounding fields, large/small, using an illustrative color multiplication. These are tonal/layout mockups, NOT exact system TintedLight/TintedDark/Clear renderings.
Previews/Platform-Layouts.png — approximate masks only. Production layers are unmasked. Native system masks, parallax, safe zones and actual surfaces still need platform tools.
Verification/ — build, assets, preservation and any separate native-review evidence; read current implementation report for exact verified matrix.

Integration
Only AppIcon.appiconset/Contents.json and its three assigned PNGs changed in the app resource tree. The original default filename remains RedComputingIcon.png; dark/tinted filenames are explicitly assigned to existing iOS appearance wells. No project setting change was necessary. The runtime WelcomeTower and onboarding media intentionally remain unchanged because they are separate assets outside requested icon scope.

Source reading limits
AGENTS.md, icon research and documentation index were read; project history was revisited in bounded historical/current sections with combined-output truncations recovered as relevant. This work is not another whole-app source audit or exhaustive log/documentation reread. Existing tests/errors from the other agent are independent of this asset task.

Apple references
https://developer.apple.com/design/human-interface-guidelines/app-icons
https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer
https://developer.apple.com/documentation/xcode/configuring-your-app-icon
Official Xcode DocumentationSearch consulted2026-12-06. HIG current layered sizes/appearances differ from legacy asset catalog: Composer supports default/dark/clear-light/clear-dark/tinted-light/tinted-dark for iOS/iPadOS/macOS; old catalog exposes default/dark/tinted. Do not invent six catalog appearance keys. Composer handles iOS/macOS/watchOS; tvOS/visionOS use native image stacks. Backgrounds full-bleed opaque, upper layers may have alpha; never pre-mask source layers. Prefer SVG for vector artwork; PNG is appropriate for this lossless rendered raster. Do not bake extra glass/refraction/bloom into layers.

Final native review
Verification/Native/NativeReview.txt lists13genuine iPhone screenshot/hierarchy pairs and a SHA256manifest. Default/dark,ClearLight/ClearDark,5requestedtints and regular/large are represented, with native dim/bright states of the SAME stock wallpaper. Not a full cross-product. ClearLight front face is lower contrast, a remaining Composer tuning concern. iPad,other system surfaces,Auto/custom wallpapers/physical devices and other matrix cells remain manual. No app launch or existing device mutation. Parent report: Documentation/AppIconImplementation.txt.
