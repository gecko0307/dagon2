# Configuration

This guide covers Dagon's built-in runtime configuration system. The engine uses `*.conf` files to store user-controllable settings.

## Syntax

Conf file consists of key-value pairs separated by semicolon:

```
optionName: optionValue;
```

optionValue can be a number, a boolean value, a vector (an array), a double-quoted string, or an identifier:

```
numberOption: 10;
boolOption: true;
vectorOption: [0.5, 1.0, 1.0];
stringOption: "Some text";
copyOption: numberOption;
```

Boolean `false` is the same as number `0`, `true` is the same as `1`.

Lines beginning with double slash (`//`) are treated as comments and ignored:

```
// Some comment
```

Properties can reference other properties:

```
numberOption2: numberOption;
```

String values can contain references to other properties using the `${propertyName}` syntax. The reference is replaced with the value of the specified property when the configuration is parsed:

```
baseOption: "World";
interpolatedOption: "Hello, ${baseOption}!";
```

After parsing, `interpolatedOption` contains `"Hello, World!"`.

The referenced property must be defined before it is used.

A literal dollar sign can be written as `$$`:

```
price: "Cost: $$100";
```

A property can have a platform-specific variant by appending a platform postfix to its name:

```
somePath.windows.x86_64: "C:/somewhere";
somePath.linux.x86_64: "/somewhere";
```

When running on a specific platform, its platform-specific variant overrides the generic property. If no platform-specific variant is defined, the generic value is used.

Supported OS postfixes:

```
.windows
.linux
.mac
.bsd
.posix
.android
.ios
```

CPU postfix is optional. Supported CPU postfixes:

```
.x86
.x86_64
.arm
```

## Built-in Conf Files

Dagon recognizes a number of built-in `*.conf` files (`settings.conf`, `render.conf`, `input.conf`, `audio.conf`) that are loaded from each VFS-mounted path. User-defined `*.conf` files (in APPDATA and custom paths) override root ones (in executable directory).

Built-in *.conf files are fully reserved for Dagon's internal mechanisms, and it is not recommended to use them for storing game-specific settings. The engine doesn't modify them, so you can implement a visual configurator in your game that modifies these files.

### settings.conf

`settings.conf` contains runtime settings recognized by the `Application` class. If the file doesn't exist, the engine will print a warning and run with default settings.

For `settings.conf` files the application defines the following built-in variables that you can access in custom properties:

* `exePath` - absolute path of the executable, including the executable file name
* `exeDirectory` - absolute directory where the executable is located
* `appDataPath` - absolute path of the game data folder. This is usually in `APPDATA` under Windows or in `HOME` under Linux. Game data folder can be used to store user-specific data, such as mods and save files.

Log settings:

* `log.enabled` - `0` or `1`, disables or enables the logger. Default is `1`
* `log.level` - numeric constant, minimum verbosity level of the logger. Default is `Debug` in debug builds and `Info` in release builds. Supported options are:
  * `All` = `0` - prints all messages
  * `Debug` = `1` - debug mode, prints all messages
  * `Info` = `2` - prints informational messages, warnings and errors
  * `Warning` = `3` - prints warnings and errors
  * `Error` = `4` - prints only errors
  * `FatalError` = `5` - prints only fatal errors
* `log.toStdout` - `0` or `1`, disables or enables printing log messages to the standard output (console). Default is `1`
* `log.timestampTags` - `0` or `1`, disables or enables timestamps in log messages. Default is `0`
* `log.levelTags` - `0` or `1`, disables or enables level tags in log messages. Default is `1`
* `log.file` - enables logging to file, specifying the filename. File output for the logger is disabled by default

VFS settings:

* `vfs.appDataFolder` - game data folder name in `APPDATA` directory (`HOME` under Linux). These value overrides default one hardcoded in the application
* `vfs.appDataFolder.windows` - overrides `vfs.appDataFolder` under Windows
* `vfs.appDataFolder.linux` - overrides `vfs.appDataFolder` under Linux
* `vfs.mount` - additional paths to mount in the VFS, separated by semicolon (`"my/path;my/another/path"`)
* `vfs.mount.windows` - overrides `vfs.mount` under Windows
* `vfs.mount.linux` - overrides `vfs.mount` under Linux

Window settings:

* `window.display` - the index of the display on which the game window should be displayed (in multi-display configurations). Default is `0`
* `window.width`, `window.height` - size of the game window. These values override default ones hardcoded in the application
* `window.x`, `window.y` - window position (in non-maximized windowed mode). If not specified, the window is centered on the screen
* `window.resizable` - `0` or `1`, allow the user to resize the window or not (in windowed mode). Default is `1`
* `window.maximized` - `0` or `1`, maximize the window initially. If enabled, `window.width` and `window.height` are ignored. Default is `0`
* `window.minimized` - `0` or `1`, minimize the window initially. Default is `0`
* `window.borderless` - `0` or `1`, enables or disables window decoration. Default is `0`
* `window.hiDPI` - `0` or `1`, hints that the application is hiDPI-aware. If enabled, the actual drawable area of the window will be larger than the window itself (by multiplier available as `Application.pixelRatio`) on appropriate displays. Default is `0`
* `window.title` - window title text. This value overrides default one hardcoded in the application
* `window.HDROutput` - `0` or `1`, enables or disables HDR display support

Application settings:

* `fullscreen` - `0` or `1`, run in windowed or fullscreen mode. This value overrides default one hardcoded in the application
* `fullscreenWindowed` - `0` or `1`, enables "windowed fullscreen" mode. The application runs in a borderless screen-sized window, which allows for easy switching to other applications. Default is `0`
* `vsync` - numeric constant, vertical synchronization mode. Default is `Mailbox`, but it may be not supported on some systems, in which cases it falls back to `On`. Supported options are:
  * `Off` = `0` - no synchronization, immediate buffer swap. May cause screen tearing
  * `On` = `1` - synchronization with the vertical retrace. Eliminates tearing, but can cause input lag. Limits the frame rate to display refresh rate
  * `Mailbox` = `2` - Mailbox VSync mode. Eliminates tearing while reducing input lag by replacing queued frames with the newest rendered frame. Allows higher frame rates
* `updatesPerSecond` - number of logic updates per second (UPS). This can be set to `auto` or `0` to synchronize updates with the display refresh rate. Default is `60`
* `maxTimersCount` - maximum number of simultaneous timers. Default is `1024`. `0` is treated as a default number
* `hideConsole` - `0` or `1`, show or hide the console window. It is convenient to leave it when debugging the game and hide it for end users. Default is `0`
* `supersampling` - supersampling factor. `1` means original resolution, `2` means double resolution
* `stereoRendering` - `0` or `1`. Reserved option

Locale settings:

* `localesPath` - path to the folder containing translation files. Default is `"locale"`
* `locale` - locale that should be loaded. This option overrides automatically selected locale based on system language and region. For example, `locale: "en_US";` means that application will try load `locale/en_US.lang` file and will ignore system language

GPU settings:

* `gpu.backend` - a numeric constant. Specifies the underlying graphics API. Default is `Auto`
  * `Auto` = `0` - let the engine choose the optimal backend automatically
  * `Vulkan` = `1` - use Vulkan
  * `D3D12` = `2` - use Direct3D 12
* `gpu.shaderCache.enabled` - `0` or `1`, cache compiled shader binaries (SPIR-V code) to files for reuse instead of compiling shaders on each run. Default is `1`
* `gpu.shaderCache.path` - path to a folder for storing cached shader binaries. Default is `"data/__internal/shader_cache"`
* `gpu.shaderCache.path.windows` - overrides `gpu.shaderCache.path` under Windows
* `gpu.shaderCache.path.linux` - overrides `gpu.shaderCache.linux` under Windows
* `gpu.shaderCache.enableLogging` - `0` or `1`, switch logging of shader cache operations
* `gpu.textureCache.enableLogging` - `0` or `1`, switch logging of texture cache operations
* `gpu.debugOutput` - `0` or `1`, force disable or enable GPU debug output. Default is `1` in debug builds, `0` in release builds. This option is ignored if `logLevel` is higher than `"debug"`
* `gpu.anisotropicFiltering` - `0` or `1`, disable or enable anisotropic filtering by default for all textures. Default is `0`
* `gpu.defaultTextureAnisotropy` - default anisotropic filtering level for all textures loaded using the asset manager. The value is clamped between `1.0` and the maximum anisotropy supported by hardware (`"auto"`). If anisotropic filtering is not supported, this is set to `1.0`. Default is `1.0`

Shared libraries:

* `SDL3.path` - path to SDL3 shared library. If empty string specified, the path is automatically determined by the library loader. If `"auto"` specified (default case), `"SDL3.dll"` is used under Windows, and `"libSDL3.so.0"` is used under Linux
* `SDL3Image.path` - path to SDL3_Image shared library. If empty string specified, the path is automatically determined by the library loader. If `"auto"` specified (default case), `"SDL3_Image.dll"` is used under Windows, and `"libSDL3_image.so"` is used under Linux
* `FreeType.path` - path to FreeType shared library. If empty string specified, the path is automatically determined by the library loader. If `"auto"` specified (default case), `"freetype-6.dll"` is used under Windows, and under Linux the path is automatically determined by the library loader
* `KTX.path` - path to libktx shared library. If empty string specified, the path is automatically determined by the library loader. If `"auto"` specified (default case), `"ktx.dll"` is used under Windows, and `"libktx.so"` is used under Linux
* `Assimp.path` - path to Assimp shared library. If empty string specified, the path is automatically determined by the library loader. If `"auto"` specified (default case), `"Assimp.dll"` is used under Windows, and `"libassimp.so"` is used under Linux

Event manager settings:

* `events.keyRepeat` - enable repeated triggering of "key down" events when user presses and holds a key. This is generally only useful for text input in GUI applications. Default is `0`
* `events.gamepadAxisThreshold` - defines maximum value of controller axis for normalization. Default is `32639`
* `events.graphicsTablet.enabled` - `0` or `1`, disable or enable graphics tablet events (if device is available). Default is `1`

Scripting engine settings:

* `gscript.enabled` - `0` or `1`, disable or enable scripting. If this set to `0`, `BaseGame.gscript` will not be available. Default is `1`.

### render.conf

Recognized by the `Game` class, applied to the `Game.renderer`.

* `profile` - numeric constant, renderer quality profile. Default is `2`. All explicitly defined options below override the profile. Supported values are:
  * `LowQuality` = `0`
  * `HighQuality` = `1`
  * `UltraQuality` = `2`

* `decals.enabled` - `0` or `1`, disable or enable decals. Default is `1`

* `selfIllumination.enabled` - `0` or `1`, disable or enable self-illumination (material emission). Default is `1`

* `sunLight.enabled` - `0` or `1`, disable or enable sun light. Default is `1`

* `lightVolumes.enabled` - `0` or `1`, disable or enable light volumes (positional lights). Default is `1`

* `fog.enabled` - `0` or `1`, disable or enable fog. Default is `1`

* `ssao.enabled` - `0` or `1`, disable or enable screen-space ambient occlusion. Default is `1` in high/ultra quality profile, and `0` in low quality profile
* `ssao.samplesMin` - minimum number of SSAO integration samples per pixel. Default is `20` in high/ultra quality profile, and `10` in low quality profile
* `ssao.samplesMax` - maximum number of SSAO integration samples per pixel. Default is `40` in high/ultra quality profile, and `10` in low quality profile
* `ssao.radius` - maximum radius of occlusion detection in world units. Default is `1.0`
* `ssao.power` - SSAO power. The greater is power, the sharper is the occlusion effect. Default is `1.0`
* `ssao.temporalAccumulation` - `0` or `1`
* `ssao.denoise` - `0` or `1`
* `ssao.halfResolution` - `0` or `1`

* `sslr.enabled` - `0` or `1`, disable or enable screen-space reflections. Default is `1` in high/ultra quality profile, and `0` in low quality profile
* `sslr.samplingFunction` - numeric constant. Sampling function that affects surface normals distribution. Default value is `GGX_VNDF`. Supported values are:
  * `PerfectMirror` = `0` - reflective surfaces behaves like perfect mirrors (no blurry reflections)
  * `GGX` = `1` - basic GGX importance sampling, enables blurry reflections. Causes undersampling for low roughness values
  * `GGX_VNDF` = `2` - results in a lot more precise importance sampling for low roughness values
* `sslr.samples` - the maximum number of steps the ray-tracer takes along the reflection ray direction to find a surface intersection. Higher values increase accuracy, allowing rays to catch smaller details. Lower values improve performance but can cause missing reflections or banding artifacts
* `sslr.refineSamples` - the number of refinement steps taken after a rough intersection is found. It performs a binary search between the last "miss" and the first "hit" cell. This process eliminates jagged edges along surface boundaries with minimal performance cost
* `sslr.maxRayDistance` - the maximum world-space distance a reflection ray can travel before giving up. Objects further away than this value will not be reflected
* `sslr.hitThickness` - the assumed thickness of objects in the depth buffer during an intersection. Prevents rays from passing entirely through thin objects
* `sslr.velocitySensitivity` - a multiplier applied to the speed of a reflection pixel. Controls the influence of the screen-space velocity to the reflection coherence. Lower values make the denoiser more tolerant to movements, but increase trailing. Higher values cause the denoiser to instantly drop the history at the slightest movement, preventing trailing/ghosting artifacts but increasing stochastic noise
* `sslr.historyWeight` - the blend weight given to the current frame's reflection when a pixel is completely static (velocity == 0). Lower value means that the static reflection will be as noise-free as possible
* `sslr.motionWeight` - the blend weight given to the current frame's reflection when a pixel's movement exceeds the velocity threshold. Higher value discards the history buffer during fast motion, sacrificing noise cleanup, but completely eliminating trailing/ghosting artifacts.
* `sslr.blur` - `0` or `1`, disable or enable reflection blur. Default is `0`
* `sslr.blurRadius` - reflection blur radius
* `sslr.halfResolution` - `0` or `1`

* `motionBlur.enabled` - `0` or `1`, disable or enable motion blur filter. Default is `1` in high/ultra quality profile, and `0` in low quality profile
* `motionBlur.samples` - 
* `motionBlur.framerate` - 
* `motionBlur.randomness` - 
* `motionBlur.minDistance` - 
* `motionBlur.maxDistance` - 
* `motionBlur.radialBlurAmount` - 

* `glow.enabled` - `0` or `1`, disable or enable glow filter. Default is `0`
* `glow.viewScale` - a number between `0.0` and `1.0` that indicates a uniform scale of the glow buffer resolution. For example, `0.5` will give 1/4 of the main framebuffer. This is useful as a quality/performance tradeoff on low-end machines. Default is `0.5`
* `glow.radius` - radius of the glow blur in pixels. Default is `5`
* `glow.normalizedRadius` - resolution-independent blur radius. If present, the post-processing pipeline will ignore specified `glow.radius` and determine the radius dynamically based on a fraction (`0.0`..`1.0`) of the game window's height. For example, for `0.005` at 1080p rendering actual blur radius will be 6 pixels
* `glow.threshold` - minimum luminance that gives the glow effect. Default is `0.8`
* `glow.intensity` - overall brightness of the glow effect. Default is `0.2`
* `glow.softKnee` - a number between `0.0` and `1.0`. Smoothness of luminance threshold, used to prevent hard clipping. Default is `0.5`
* `glow.maxEnergy` - maximum light energy carried by the glow effect, used to prevent overly bright highlights. Default is `8.0`

* `tonemapping.enabled` - `0` or `1`, disable or enable AgX tone mapping filter. Default is `1`
* `tonemapping.look` -
* `tonemapping.look.offset` -
* `tonemapping.look.slope` -
* `tonemapping.look.power` -
* `tonemapping.look.saturation` -

* `vignette.enabled` - `0` or `1`, disable or enable vignetting. Default is `0`
* `vignette.strength` - a number between `0.0` and `1.0`, opacity of the vignetting effect. Default is `1.0`
* `vignette.size` - the size of the vignette in the form [width / 2, height / 2]. To make a vignette that starts fading in halfway between the center and edges of UV space you would pass in `[0.25, 0.25]`
* `vignette.roundness` - how round the vignette will be. A value from `0` to `1` where `1` is perfectly round (forming a circle or oval) and `0` is not round at all (forming a square or rectangle)
* `vignette.feathering` - UV distance at which the vignette stops fading in. The vignette will start fading in at the edge of the values provided by size, and will be fully faded in at `[size.x + feathering, size.y + feathering]`. A value of zero results in a hard edge

* `lensDistortion.enabled` - `0` or `1`, disable or enable lens distortion filter. Default is `1` in high/ultra quality profile, and `0` in low quality profile
* `lensDistortion.scale` - 
* `lensDistortion.dispersion` - 
* `lensDistortion.useRadialDistortion` - `0` or `1`
* `lensDistortion.k1` - 
* `lensDistortion.k2` - 

* `dof.enabled` - `0` or `1`, disable or enable depth of field filter. Default is `0`
* `dof.autofocus` - `0` or `1`, automatically determine focal depth based on distance to the point in the middle of the screen. If this is set to `0`, `dof.focalDepth` is used. Default is `1`
* `dof.focalDepth` - the distance between the back focal plane (sensor) and the front focal plane (main focal point). Used only in manual focusing mode. Measured in meters. Default is `1.0`
* `dof.focalLength` - the distance between the lens's optical center and the sensor when focused at infinity. Measured in millimeters. Default is `20`
* `dof.fStop` - the relative aperture of the lens, controls the depth of field. Default is `16` (f/16)
* `dof.circleOfConfusion` - the maximum diameter of a blur spot on an image that the human eye still perceives as sharp. Measured in millimeters. Default is `0.03`
* `dof.pentagonBokeh` - `0` or `1`, use pentagon-shaped aperture instead of a circular aperture. Default is `0`
* `dof.pentagonBokehFeather` - a number between `0.0` and `1.0`, feathering (smoothing) factor of pentagon-shaped bokeh edges. Default is `0.4`
* `dof.manual` - `0` or `1`, use manual depth of field mode. Default is `0`
* `dof.nearStart` - near-side sharpness threshold
* `dof.nearDistance` - the distance at which near-side focus blur reaches its maximum
* `dof.farStart` - far-side sharpness threshold
* `dof.farDistance` - the distance at which far-side focus blur reaches its maximum

* `antialiasing` - numeric constant, anti-aliasing algorithm. Default is `SMAA` in high/ultra quality profile, and `FXAA` in low quality profile. Supported values are:
  * `None` = `0` - disable anti-aliasing
  * `FXAA` = `1` - fast approximate anti-aliasing
  * `SMAA` = `2` - subpixel morphological anti-aliasing

* `sharpening.enabled` - `0` or `1`, disable or enable sharpening filter. Default is `1` in high/ultra quality profile, and `0` in low quality profile
* `sharpening.strength` -

* `cc.enabled` - `0` or `1`, disable or enable color correction. If enabled, the following color correction settings are applied. Default is `0`
* `cc.brightness` - scales overall lightness of a scene. `0.0` is identity brightness, negative values make the image darker, positive values make the image brighter. Default is `0.0`
* `cc.contrast` - adjusts difference between dark and bright regions. `1.0` is identity contrast, smaller values decrease contrast, larger values increase contrast. Default is `1.0`
* `cc.saturation` - scales color intensity. `1.0` is identity saturation, smaller values desaturate the image (`0.0` gives monochrome look), larger values oversaturate the image. Default is `1.0`
* `cc.colorMatrix` - 4x4 row-major color correction matrix that overrides brightness/contrast/saturation, if specified. Directly used to transform the input color

* `lut.enabled` - `0` or `1`, disable or enable LUT color grading. If LUT is used, `cc.*` parameters are ignored, and color adjustment is overridden with color lookup from a texture. Default is `0`
* `lut.file` - path to the LUT file, usually a lossless image that encodes a 3D color space. This parameter supports DDS 3D texture and GPUImage LUT. The loaded LUT is automatically converted to 3D texture, enabling efficient trilinear sampling in the shader
* `lut.format` - numeric constant. Specifies the exchange format of the LUT. Default is `2`
  * `Undefined` = `0` - unknown format. This means that LUT will be loaded but not applied; usage is application-specific. The loaded LUT asset is available as `BaseGame.colorLUT`
  * `GPUImage` = `1` - [GPUImage](https://github.com/bradlarson/gpuimage) LUT. Use `data/__internal/textures/lut.png` as an identity GPUImage LUT
  * `Hald` = `2` - [Hald CLUT](https://www.quelsolaar.com/technology/clut.html). Use `data/__internal/textures/hald_clut.png` as an identity Hald CLUT
  * `Texture3D` = `3` - 3D texture. Used directly without conversion. Specify this if the LUT is stored as a 3D texture in DDS or KTX container
  * `CUBE` = `4` - CUBE LUT. Loaded to RGBA32F 3D texture
* `lut.linear` - `0` or `1`, disable or enable linear color input for LUT color grading. This should match LUT's own color space. Default is `0` which means gamma-corrected input is assumed

### input.conf

`input.conf` contains input bindings recognized by the `InputManager` class.

Binding definition format consists of device type and name (or number) corresponding to button or axis of this device.

- `kb` - keyboard (`kb_up`, `kb_w`, etc.)
- `ma` - mouse axis (`ma_x`, `ma_y`)
- `mb` - mouse button (`mb_left`, `mb_right`, etc.)
- `ga` - gamepad axis (`ga_leftx`, `ga_lefttrigger`, etc.)
- `gb` - gamepad button (`gb_a`, `gb_x`, etc.)
- `va` - virtual axis, has special syntax, for example: `va(kb_up, kb_down)`

`ga` and `gb` bindings accept optional gamepad index, for example: `gb[0]_x` or `ga[1]_lefty`. Up to 4 gamepads are supported. Default gamepad index is 0.

Example:

```
forward: "kb_w, kb_up, gb[0]_b";
back: "kb_s, kb_down, gb[0]_a";
left: "kb_a, kb_left";
right: "kb_d, kb_right";
jump: "kb_space";
interact: "kb_e";
```

Supported key names:

- `kb_a` .. `kb_z`, `kb_0` .. `kb_9`
- `kb_-`, `kb_=`, `kb_[`, `kb_]`, `kb_\`, `kb_#`, `kb_;`, `kb_'`, `kb_,`, `kb_.`, `kb_/`
- `kb_return`, `kb_escape`, `kb_backspace`, `kb_delete`, `kb_tab`, `kb_space`, `kb_capsLock`
- `kb_f1` .. `kb_f24`
- `kb_printscreen`, `kb_scrolllock`, `kb_numlock`, `kb_pause`, `kb_insert`, `kb_home`, `kb_pageup`, `kb_pagedown`, `kb_end`
- `kb_left`, `kb_right`, `kb_up`, `kb_down`
- `kb_left_ctrl`, `kb_left_shift`, `kb_left_alt`, `kb_left_gui`
- `kb_right_ctrl`, `kb_right_shift`, `kb_right_alt`, `kb_right_gui`
- `kb_keypad_0` .. `kb_keypad_9`
- `kb_keypad_/`, `kb_keypad_*`, `kb_keypad_-`, `kb_keypad_+`, `kb_keypad_=`, `kb_keypad_enter`, `kb_keypad_.`, `kb_keypad_,`, `kb_keypad_00`, `kb_keypad_000`
- `kb_keypad_(`, `kb_keypad_)`, `kb_keypad_{`, `kb_keypad_}`, `kb_keypad_tab`, `kb_keypad_backspace`
- `kb_keypad_a`, `kb_keypad_b`, `kb_keypad_c`, `kb_keypad_d`, `kb_keypad_e`, `kb_keypad_f`
- `kb_keypad_xor`, `kb_keypad_^`, `kb_keypad_%`, `kb_keypad_<`, `kb_keypad_>`, `kb_keypad_&`, `kb_keypad_&&`, `kb_keypad_|`, `kb_keypad_||`, `kb_keypad_:`, `kb_keypad_#`, `kb_keypad_space`, `kb_keypad_@`, `kb_keypad_!`
- `kb_keypad_memstore`, `kb_keypad_memrecall`, `kb_keypad_memclear`, `kb_keypad_memadd`, `kb_keypad_memsubtract`, `kb_keypad_memmultiply`, `kb_keypad_memdivide`
- `kb_keypad_+/-`, `kb_keypad_clear`, `kb_keypad_clearentry`, `kb_keypad_binary`, `kb_keypad_octal`, `kb_keypad_decimal`, `kb_keypad_hexadecimal`
- `kb_mediaplay`, `kb_mediapause`, `kb_mediarecord`, `kb_mediafastforward`, `kb_mediarewind`, `kb_mediatracknext`, `kb_mediatrackprevious`, `kb_mediastop`, `kb_mediaplaypause`, `kb_mediaselect`
- `kb_nonusbackslash`, `kb_application`, `kb_power`
- `kb_execute`, `kb_help`, `kb_menu`, `kb_select`, `kb_stop`, `kb_again`, `kb_undo`, `kb_cut`, `kb_copy`, `kb_paste`, `kb_find`, `kb_mute`, `kb_volumeup`, `kb_volumedown`
- `kb_international_1` .. `kb_international_9`
- `kb_language_1` ..`kb_language_9`
- `kb_alterase`, `kb_sysreq`, `kb_cancel`, `kb_clear`, `kb_prior`, `kb_separator`, `kb_out`, `kb_oper`, `kb_clear_/_again`, `kb_crsel`, `kb_exsel`
- `kb_thousandsseparator`, `kb_decimalseparator`, `kb_currencyunit`, `kb_currencysubunit`
- `kb_modeswitch`, `kb_sleep`, `kb_wake`, `kb_channelup`, `kb_channeldown`
- `kb_eject`, 
- `kb_ac_new`, `kb_ac_open`, `kb_ac_close`, `kb_ac_exit`, `kb_ac_save`, `kb_ac_print`, `kb_ac_properties`, `kb_ac_search`, `kb_ac_home`, `kb_ac_back`, `kb_ac_forward`, `kb_ac_stop`, `kb_ac_refresh`, `kb_ac_bookmarks`
- `kb_softleft`, `kb_softright`
- `kb_call`, `kb_endcall`

Supported mouse button and axis names:

- `mb_left`, `mb_middle`, `mb_right`, `mb_x1`, `mb_x2`
- `ma_x`, `ma_y`

Supported gamepad button and axis names:

- `gb_dpup`, `gb_dpdown`, `gb_dpleft`, `gb_dpright`
- `gb_a`, `gb_b`, `gb_x`, `gb_y`
- `gb_back`, `gb_guide`, `gb_start`
- `gb_leftstick`, `gb_rightstick`
- `gb_leftshoulder`, `gb_rightshoulder`
- `gb_misc` (Xbox Series X share button, PS5 microphone button, Nintendo Switch Pro capture button, Amazon Luna microphone button)
- `gb_paddle1`, `gb_paddle2`, `gb_paddle3`, `gb_paddle4` (Xbox Elite paddles in order, facing the back: upper left, upper right, lower left, lower right)
- `gb_touchpad` (PS4/PS5 touchpad button)
- `ga_leftx`, `ga_lefty`
- `ga_rightx`, `ga_righty`
- `ga_triggerleft`, `ga_triggerright`

### audio.conf

Recognized by the `AudioManager` class of the dagon:audio extension.

* `enabled` - `0` or `1`
* `backend` - string, backend API for audio output. This option is platform-specific: not all backends work on all platforms. It is recommended to change backend only if automatically selected one is not working. Supported options are:
  * `"auto"` - default value, backend is automatically selected
  * `"SDL1"` - cross-platform
  * `"SDL2"` - cross-platform
  * `"SDL3"` - cross-platform (normally automatically selected option because SDL3 is Dagon's core dependency)
  * `"PortAudio"` - cross-platform
  * `"WinMM"` - Windows-only
  * `"XAudio2"` - Windows-only
  * `"WASAPI"` - Windows-only
  * `"DirectSound"` - Windows-only
  * `"ALSA"` - Linux-only
  * `"JACK"` - Linux-only
  * `"OSS"` - Linux-only
  * `"OpenAL"` - cross-platform
  * `"MiniAudio"` - cross-platform
  * `"NoSound"` - disables sound output
* `channels` - number of audio output channels. To use 5.1, specify `6`. To use 7.1, specify `8`. When using multichannel output, dagon:audio will map 3D sound to the specified number of channels for surround effect. Default is `2` (stereo)
* `sampleRate` - output sample rate in Hz. Automatically chosen by default (`"auto"`)
* `bufferSize` - output buffer size in bytes. Automatically chosen by default (`"auto"`)
* `master.volume` - a number in 0.0..1.0 range. Global audio output volume. Default is `1.0`
* `master.fadeInDuration` - master volume fade-in in seconds. This is used to smoothly increase volume after the initialization, so that there will be no unpleasant "click" noise. Default is `0.25`
* `music.enabled` - `0` or `1`. Disables or enables playing of sounds created as `SoundClass.Music`. Default is `1`
* `music.volume` - a number in 0.0..1.0 range. Background music volume (for sounds created as `SoundClass.Music`). Default is `0.5`
* `sfx.enabled` - `0` or `1`. Disables or enables playing of sounds created as `SoundClass.SFX`. Default is `1`
* `sfx.volume` - a number in 0.0..1.0 range. Sound effects volume (for sounds created as `SoundClass.SFX`). Default is `0.5`
* `multimediaKeysEnabled` - `0` or `1`. Use multimedia keys found on some keyboards to control the active playlist. Note that audio players often hijack multimedia keypresses, in which cases they are not detected by Dagon. Default is `1`
