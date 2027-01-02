# Dagon Engine 2

<img align="left" alt="dagon logo" src="https://github.com/gecko0307/dagon/raw/master/logo/dagon-logo-320.png" width="100" style="vertical-align:top" />

Feature-rich, performant, easy to use, extensible desktop game development framework for [D language](https://dlang.org/), an [SDL3](https://github.com/libsdl-org/SDL) port of [Dagon Engine 1.x](https://github.com/gecko0307/dagon). Works on Windows and Linux.

If you like Dagon, support it on [Patreon](https://www.patreon.com/gecko0307) or [Liberapay](https://liberapay.com/gecko0307). You can also make a one-time donation in crypto via [NOWPayments](https://nowpayments.io/donation/gecko0307). I appreciate any support. Thanks in advance!

**Note**: this project is not connected to Dagon engine by Senscape.

**Note for skeptics**: Dagon is not a "vibe-coded" project! It was entirely written by hand from scratch. While Dagon is not an ideologically motivated anti-AI project, I am very wary of pull requests written entirely with the help of AI. Human-written code will always have higher priority.

[![DUB Package](https://img.shields.io/dub/v/dagon2.svg)](https://code.dlang.org/packages/dagon2)
[![DUB Downloads](https://img.shields.io/dub/dt/dagon2.svg)](https://code.dlang.org/packages/dagon2)
[![License](http://img.shields.io/badge/license-boost-blue.svg)](http://www.boost.org/LICENSE_1_0.txt)

## Screenshots

[![Screenshot 1](https://blog.pixperfect.online/wp-content/uploads/2026/12/demo_iqqoVtFfEk.jpg)](https://blog.pixperfect.online/wp-content/uploads/2026/12/demo_iqqoVtFfEk.jpg)
[![Screenshot 2](https://blog.pixperfect.online/wp-content/uploads/2026/12/dagon2-cyberpunk-scene.jpg)](https://blog.pixperfect.online/wp-content/uploads/2026/12/dagon2-cyberpunk-scene.jpg)
[![Screenshot 3](https://blog.pixperfect.online/wp-content/uploads/2026/04/dagon2-pbr-test3.jpg)](https://blog.pixperfect.online/wp-content/uploads/2026/04/dagon2-pbr-test3.jpg)
[![Screenshot 4](https://blog.pixperfect.online/wp-content/uploads/2026/08/dagon-sponza-new.jpg)](https://blog.pixperfect.online/wp-content/uploads/2026/08/dagon-sponza-new.jpg)

## Features

> Note: Dagon 2 is in active development. Not all features and extensions of Dagon 1.0 are ported yet.

* Vulkan and Direct3D 12 backends
* Multi-format shader binary cache that supports SPIR-V, DXBC, DXIL and MSL
* Scene graph
* Virtual file system
* Native [OBJ](https://en.wikipedia.org/wiki/Wavefront_.obj_file) format support. [glTF 2.0](https://www.khronos.org/gltf/), [FBX](https://en.wikipedia.org/wiki/FBX) and many other model formats support via [Assimp](https://github.com/assimp/assimp) library
* Textures in PNG, JPEG, WebP, AVIF, DDS, KTX, KTX2, HDR, SVG and many other formats
* Texture compression support: S3TC (DXTn), RGTC, BPTC, [Basis Universal](https://github.com/BinomialLLC/basis_universal). Built-in DXT1, DXT5, RGTC (BC4, BC5) and BPTC compressors. DDS exporter
* GPU-based texture resizing with separable Lanczos filter support
* Video support using [libVLC](https://www.videolan.org/vlc/libvlc.html)
* Runs in windowed, fullscreen and borderless fullscreen modes
* HiDPI support
* Mailbox Vsync support
* Hybrid rendering pipeline: deferred for opaque materials, forward for transparent materials and materials with custom shaders
* Physically based rendering (PBR) with GGX microfacet BRDF. Metallic-roughness workflow
* HDR rendering with AgX tonemapper. HDR displays (scRGB) support
* HDRI environment maps. Equirectangular HDRI to cubemap conversion. GPU-based cubemap prefiltering with importance sampling. Loading prebaked cubemaps from DDS or KTX files
* Directional lights with cascaded shadow maps (CSM)
* Spherical and tube area lights with virtualized dual-paraboloid shadow maps (VDPSM)
* Spot lights with perspective shadow maps (PSM)
* Normal mapping, parallax mapping
* Deferred decals with normal mapping and PBR material properties
* Ground Truth Ambient Occlusion (GTAO)
* Physically-based stochastic screen-space local reflections (SSSLR)
* Hair rendering using Kajiya-Kay anisotropic BRDF
* Cinematic post-processing: depth of field, lens distortion, motion blur, glow, vignetting, color correction, contrast adaptive sharpening
* CUBE, Hald CLUT and GPUImage LUT support as interchange formats for real-time color correction
* Subpixel Morphological Anti-Aliasing (SMAA)
* Input from keyboard, mouse and up to 4 gamepads. Input manager with abstract bindings and file-based configuration
* Graphics tablet input (Windows-only)
* Ownership memory model
* Entity-component model
* Fast arena allocator
* Compute shaders
* Built-in camera logics for easy navigation: freeview and first person views
* Rigid body dynamics using [Jolt Physics](https://github.com/jrouwe/JoltPhysics)
* Internationalization support
* GUI extension based on [Dear ImGui](https://github.com/ocornut/imgui)
* Native file open/save dialogs (for Windows, GTK, and Qt)
* 2D/3D sound. Various audio formats support including WAV, MP3, OGG/Vorbis, FLAC. Stereo, 5.1, 7.1 support
* Microservices and worker threads for running tasks in background, so that they don't block the main game loop
* Asynchronous thread-safe messaging. Use the message broker built into the event system to communicate between threads and the main loop
* Built-in [GScript3](https://github.com/gecko0307/gscript3) virtual machine, compiler and scripting API.

## System Requirements

Recommended system requirements (for Full HD rendering at 60 fps):

- **CPU:** Intel Core i3-10100 / AMD Ryzen 3 3100
- **RAM:** application-dependent, usually 8 Gb minimum
- **GPU:** Vulkan-capable, tested on GeForce RTX 30
- **VRAM:** application-dependent, 6 Gb minimum
- **OS:** 64-bit Windows or Linux.

## Usage

To build Dagon with DUB, either add it as a dependency to your application (`dub add dagon2`), or generate a project template (`dub init --type=dagon2`).

We strongly recommend using [LDC](https://github.com/ldc-developers/ldc) and compiling in release mode to achieve maximum CPU performance:

```
dub build --compiler=ldc2 --build=release-nobounds
```

To use Dagon repository directly instead of a release (for example, to modify the engine), you can clone it with Git and specify the local path to the `dagon2` dependency in your `dub.json` or `dub.selections.json`:

```json
"dagon2": { "path": "path/to/your/dagon2/copy" }
```

Do not delete `data/__internal` folder! It is used to store engine's internal data such as shaders and textures.

## Runtime Dependencies

- [SDL](https://www.libsdl.org) 3.4
- [SDL_Image](https://github.com/libsdl-org/SDL_image) 3.2
- [FreeType](https://www.freetype.org) 2.8.1
- [GLSLang](https://github.com/khronosGroup/glslang)
- [SPIRV-Cross](https://github.com/khronosgroup/spirv-cross)
- [Assimp](https://github.com/assimp/assimp)
- [libktx](https://github.com/KhronosGroup/KTX-Software)
- [Jolt Physics](https://github.com/jrouwe/JoltPhysics) via [joltc](https://github.com/amerkoleci/joltc) wrapper
- [libwebp](https://chromium.googlesource.com/webm/libwebp) for WebP support (optional)
- [libtiff](https://libtiff.gitlab.io/libtiff/) for TIFF support (optional)
- [Dear ImGui](https://github.com/ocornut/imgui) via [cimgui](https://github.com/cimgui/cimgui) wrapper (optional)
- [PhysFS](https://github.com/icculus/physfs) (optional)
- [SoLoud](https://github.com/gecko0307/soloud) (optional)
- [libVLC](https://www.videolan.org/vlc/libvlc.html) (optional)

Dependencies are automatically deployed on 64-bit Windows and Linux. Under Linux, if you want to use local libraries in Windows way (from application's working directory rather than from the system), add the following to your `dub.json`:

```
"lflags-linux": ["-rpath=$$ORIGIN"]
```

On Windows, some dependencies require Visual C++ v14 Redistributable. You can download an official installer [here](https://aka.ms/vc14/vc_redist.x64.exe). It is recommended to bundle vc_redist.x64.exe with your application's installer for end users.

## Known Limitations

- The engine doesn't support macOS yet.
- `dagon:openvr` extension from Dagon 1.x won't be ported because interop between SDL GPU and OpenVR is not possible; SDL deliberately abstracts and hides the underlying native graphics API handles. OpenXR support is planned for the long term, but will not happen until SDL 3.6.0.

## Documentation

API reference in HTML format can be generated from source code using ddox (`dub build -b ddox`). Be aware that documentation is currently incomplete.

`doc` folder contains Markdown sources for the *Dagon 2 Guidebook* that can be compiled to PDF using [Pandoc](https://pandoc.org/): `pandoc -d pandoc.yaml`. The Guidebook contains essential information for beginner users, details on various components of the engine and the theory behind its inner mechanisms.

## License

Distributed under the Boost Software License, Version 1.0 (see accompanying file COPYING or at http://www.boost.org/LICENSE_1_0.txt). Third-party dependencies are distributed under their own [licenses](https://github.com/gecko0307/dagon2/tree/main/license).
