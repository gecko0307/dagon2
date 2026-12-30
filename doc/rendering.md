# Rendering

Dagon provides a comprehensive hybrid 3D renderer (deferred+forward) built on SDL GPU with physically-based material workflow (PBR). It is designed to be data-compatible with Blender's Eevee and gives results very close to it.

## Deferred Rendering

Deferred rendering is one of the two major techniques in rasterization. It breaks rendering into two main phases—geometry pass and light pass. First all visible geometry is rasterized into a set of fragment attribute buffers (often collectively called a G-buffer), which include depth buffer, normal buffer, color buffer, etc. Then a desired number of light bounding volumes are rasterized into a final radiance buffer. A light shader calculates radiance for a given fragment based on light's properties and G-buffer values corresponding to that fragment.

Deferred rendering has the following advantages over forward rendering:

* No hardcoded limit on light number. In practice, the number of lights is limited only by GPU fillrate, not some fixed maximum
* No hardcoded limit on light model variety. Forward rendering can handle only strictly limited set of predefined light models—usually point, spot and directional. With deferred, you can implement custom lights in addition to these. Adding a new light model is a matter of writing a new light volume shader
* No redundant GPU work. Classic forward renderer (without depth prepass) does full radiance calculation for every fragment, no matter if it will be discarded by depth test afterwards. Deferred renderer, by its nature, calculates radiance only for final visible fragments. For complex scenes this can matter a lot
* Smaller and thus faster shaders. With forward renderer you usually end up writing big, branched "ubershaders" that handle every possible lighting scenario. In deferred, all functionality is decomposed to separate smaller passes. However, deferred pipeline requires more framebuffer switches
* G-buffer can be used not only for lighting, but also for post-processing, most notably screen-space effects (SSAO, SSLR). In forward renderer this is not possible without depth and normal prepass.

There are some disadvantages as well:

* Higher VRAM and memory bandwidth requirements. This actually matters only for mobile platforms and less of an issue on desktop
* No simple way of handling transparency. You can't simply blend a fragment to G-buffer over existing data because then the resulting attributes will be meaningless. Transparent objects are usually discarded at the geometry pass and rendered in forward mode as a final step after the light pass. This means that they can't be lit with deferred light volumes and should be handled with some fallback lighting technique
* Less material variety. In a classic deferred renderer BRDF is defined by light volume shaders, so you can have different BRDFs per light, but not per material. This limitation is less critical if a renderer uses PBR principles (albedo, roughness and metallic maps, microfacet BRDF, image-based lighting, etc.). PBR, which is de-facto standard way of defining materials nowadays, allows greater variety of common materials, such as colored metals, shiny and rough dielectrics, and any combinations of them on the same surface. PBR extension of a deferred renderer comes at additional VRAM cost, but the outcome is very good. Again, objects with custom BRDFs (which you actually don't have too much in typical situations) can be rendered in forward mode
* Deferred shading is incompatible with MSAA. Common workaround is to use post-process antialiasing (FXAA, SMAA).

## Physically-Based Shading

Dagon implements the theory described in *Real Shading in Unreal Engine 4* (Karis 2013). It utilizes physically-based GGX/Trowbridge-Reitz model, analogous to Disney Principled BRDF. GGX, in turn, is based on the Cook-Torrance specular model and combines microfacet distribution term, shadowing-masking term, and Fresnel term:

$$
L_{s} = \frac{FGD}{4(N \cdot L)(N \cdot V)}
$$

**D (microfacet distribution)** - describes the statistical distribution of microfacets in the given point on a macrosurface. It measures how many microfacets are aligned facing the half-vector between the light direction and the view vector. Dagon uses the optimized GGX distribution function given in *Microfacet Models for Refraction Through Rough Surfaces* (Walter, Marschner, Li, Torrance, 2007).

**G (geometric shadowing-masking)** - describes how much light is blocked by microfacets at the given viewing angle. Masking occurs when a microfacet reflecting light toward the viewer is hidden by neighboring microfacets. Shadowing occurs when a microfacet is blocked from the light source and receives no illumination. Following Karis [2013], Dagon uses Schlick's approximation fitted to Smith shadowing-masking function to reduce computational costs while maintaining visual accuracy, rather than evaluating the full Smith GGX formulation given by Walter et al. [2007]. Disney's roughness remapping is used for analytical light sources [Burley 2012].

**F (Fresnel)** - describes the fraction of reflected light depending on the viewing angle. Dagon uses the roughness-dependent modification of Schlick's Fresnel approximation proposed by Sébastien Lagarde [2011]. It doesn't use the spherical Gaussian approximation employed by UE4.

For the diffuse part, Dagon uses the simple Lambertian model, with the BRDF normalized by `1/π`. To conserve energy, the diffuse contribution is reduced by the fraction of light reflected by the specular component:

$$
L_{d} = \frac{1}{\pi}C_{d}(N \cdot L)(1-F)(1-M)
$$

## Image-Based Lighting

IBL is a standard technique to achieve approximated global illumination in a very computationally inexpensive way, which works best in outdoor scenes. The "infinitely far" environment of a scene (such as the sky and the surrounding landscape) is pre-baked into an environment map. Environment maps are typically captured using 360° photography, or rendered from 3D scenes.

Dagon implements an industry-standard IBL method known as the split sum approximation [Karis 2013]. It splits the rendering equation into two precomputable parts: a pre-filtered environment map and a 2D lookup table, sometimes called a BRDF integration map. This red-green LUT outputs a scale (red channel) and an offset (green channel) for the Fresnel term for different roughness values and viewing angles.

To provide ambient diffuse lighting, the engine computes a diffuse irradiance cube map, which solves the Lambertian diffuse integral over the hemisphere. This is achieved via cosine-weighted importance sampling.

The specular pre-filtered cube map is generated by convolving the input cube map using GGX BRDF for different roughness levels. They are stored in the mip chain of the cube map and then sampled in the shader to get a specular reflection for the given material roughness. To eliminate noise from punctual light sources during specular convolution, Dagon implements importance sampling. This technique calculates the probability density function (PDF) of each generated light vector relative to the half-vector space, mapping the sample's solid angle onto the texture's solid angle to dynamically determine the appropriate mip-level for filtering.

All cube maps can be pre-baked using an external tool or generated in the engine at run time from an equirectangular map. Dagon implements this via GPU-accelerated importance sampling using the van der Corput-Hammersley distribution on a hemisphere [Dammertz 2012]. The computation is highly optimized and exceptionally fast.

Equirectangular mapping uses a single 2D image and spherical coordinate space to encode the environment. Equirectangular projection maps spherical coordinates to planar coordinates: meridians to vertical straight lines of constant spacing, and circles of latitude to horizontal straight lines of constant spacing. Consequently, it preserves high precision along the equator and introduces severe distortion at the poles. Most of the HDR environment maps available on the Internet use this format because of its simplicity and efficiency.

## Subsurface Scattering

Dagon's deferred pipeline supports subsurface scattering based on Hanrahan-Krueger approximation of isotropic BSSRDF, like in the Disney Principled BRDF [Hanrahan, Krueger 1993].

## Screen-Space Ambient Occlusion

Ambient occlusion is a simplest form of global illumination. Within this technique, it is assumed that the scene is uniformly lit with ambient light that is attenuated in cavities and corners. The ambient light usually takes form of a diffuse (Lambertian) IBL, and occlusion factor is used to darken it, much like a shadow map blocks a regular light on a surface.

Dagon 2 implements Ground Truth Ambient Occlusion (GTAO), introduced by Jimenez et al. [2016]. This method uses a radiometrically calibrated horizon-based formulation to match offline ray-traced AO. To reduce noise inherent to any stochastic solver, Dagon utilizes a temporal accumulation filter, averaging the occlusion factor over multiple frames using motion vectors and reprojection.

In addition to the usual diffuse occlusion, Dagon supports approximated specular occlusion based on the formula suggested by Lagarde and de Rousiers [2014]:

$$
(N \cdot V + AO)^{gloss} - 1 + AO
$$

## Multiple Scattering

Based on the paper *A Multiple-Scattering Microfacet Model for Real-Time Image-Based Lighting" (C. J. Fdez-Agüera, 2019)*.

When light hits a rough surface (roughness close to `1.0`), rays reflect off the microfacets and hit adjacent "micro-pits." In reality, they should bounce again and exit. However, standard Cook-Torrance model predicts that these blocked rays disappear. Because of this, rough metallic or dielectric objects appear too dark. The Fdez-Agüera's method returns this lost energy back to the shader with minimal computational overhead, preserving the law of conservation of energy.

## Deferred Decals

TODO

## Stochastic Screen-Space Reflections

Screen-space reflections are a technique for achieving approximated dynamic reflections in real time. The technique operates per pixel by raymarching through the depth buffer along the reflection direction and sampling the HDR buffer when the ray intersects reconstructed geometry. Given sufficient depth and screen-space precision, the basic technique can produce mirror-like reflections on smooth surfaces.

To support physically-based reflections on rough surfaces, Dagon uses stochastic sampling: the reflection ray is generated in a randomized direction, effectively sampling the specular lobe of the surfaces's BRDF. The microfacet half-vectors are importance-sampled via the GGX Visible Normal Distribution Function (VNDF) described in *"Sampling Visible GGX Normals with Spherical Caps"* [J. Dupuy, A. Benyoub 2023]. To provide high-quality pseudo-random samples, the engine uses a GPU-optimized Permuted Congruential Generator (PCG) [O'Neill 2014] to generate per-pixel stochastic jitter. This avoids the visible lattice artifacts and structured patterns that can occur with lower-quality hash functions.

Stochastic sampling inherently introduces high-frequency Monte Carlo noise due to the low number of samples available per pixel. Dagon resolves this noise through temporal accumulation. Reflection data is reprojected between frames using motion vectors and accumulated with an exponential moving average, effectively increasing the number of samples over time. This produces stable and visually convincing glossy reflections at a low runtime cost.

Like all screen-space techniques, SSR suffers from inherent information discontinuities. Ray traversal is limited to geometry represented in the current frame's depth buffer, so rays that leave the visible screen or pass behind missing screen-space information cannot produce valid intersections. This results in holes and gaps in reflections and causes reflections to disappear when their source geometry moves outside the screen—for example, when the camera looks downward. Consequently, SSR is most practical when combined with a global reflection fallback, typically provided by environment probes or image-based lighting.

## HDR

Dagon's renderer outputs radiance into a floating-point frame buffer without clamping the values to `0..1` range, so the buffer contains greater luminance information compared to traditional integer frame buffer. The final image that is visible on screen is a result of an additional tone mapping pass, which applies a non-linear luminance compression to the incoming values. Very dark and very bright pixels are compressed more, and pixels of a medium brightness are compressed less.

Dagon utilizes AgX tone mapper from Blender 4.0+ and Filament, which provides great color accuracy and balance.

Dagon also supports direct output to wide-gamut HDR swapchain without tone mapping pass. This requires HDR-capable display and operating system support.

## References

- Bruce Walter, Stephen R. Marschner, Hongsong Li, Kenneth E. Torrance, [Microfacet Models for Refraction Through Rough Surfaces](https://dl.acm.org/doi/10.5555/2383847.2383874), EGSR, 2007
- Holger Dammertz, [Hammersley Points on the Hemisphere](https://holger.dammertz.org/stuff/notes_HammersleyOnHemisphere.html), 2012
- Brian Karis (Epic Games), [Real Shading in Unreal Engine 4](https://cdn2.unrealengine.com/Resources/files/2013SiggraphPresentationsNotes-26915738.pdf). SIGGRAPH, 2013
- Brent Burley, [Physically Based Shading at Disney](https://disneyanimation.com/publications/physically-based-shading-at-disney/). Walt Disney Animation Studios, SIGGRAPH, 2012
- Eric Heitz, [Understanding the Masking-Shadowing Function in Microfacet-Based BRDFs](https://jcgt.org/published/0003/02/03/). Journal of Computer Graphics Techniques, 2014
- Sébastien Lagarde, Charles de Rousiers, [Moving Frostbite to Physically Based Rendering](https://seblagarde.wordpress.com/wp-content/uploads/2015/07/course_notes_moving_frostbite_to_pbr_v32.pdf). SIGGRAPH, 2014
- Sébastien Lagarde, [Adopting a physically based shading model](https://seblagarde.wordpress.com/2011/08/17/hello-world/), 2011
- Chetan Jags, [Image Based Lighting](https://chetanjags.wordpress.com/2015/08/26/image-based-lighting/), 2015
- Carmelo J. Fdez-Agüera, [A Multiple-Scattering Microfacet Model for Real-Time Image-Based Lighting](https://jcgt.org/published/0008/01/03/). Journal of Computer Graphics Techniques, 2019
- Christophe Schlick, [An Inexpensive BRDF Model for Physically-based Rendering](https://web.archive.org/web/20200510114532/http://cs.virginia.edu/~jdl/bib/appearance/analytic%20models/schlick94b.pdf), 1994
- Pat Hanrahan, Wolfgang Krueger, [Reflection from Layered Surfaces due to Subsurface Scattering](https://www.irisa.fr/prive/kadi/Lopez/p165-hanrahan.pdf). Princeton University, Department of Computer Science, USA, 1993
- Melissa E. O'Neill, [PCG: A Family of Simple Fast Space-Efficient Statistically Good Algorithms for Random Number Generation](https://www.pcg-random.org/pdf/hmc-cs-2014-0905.pdf). Harvey Mudd College, Computer Science Department, USA, 2014.
- Eric Heitz, [Sampling the GGX Distribution of Visible Normals](https://jcgt.org/published/0007/04/01/). Journal of Computer Graphics Techniques, 2018
- Jonathan Dupuy, Anis Benyoub (Intel Corporation), [Sampling Visible GGX Normals with Spherical Caps](https://arxiv.org/abs/2306.05044), High-Performance Graphics 2023
- Jorge Jimenez, Xian-Chun Wu, Angelo Pesce, Adrian Jarabo, [Practical Real-Time Strategies for Accurate Indirect Occlusion](https://www.activision.com/cdn/research/Practical_Real_Time_Strategies_for_Accurate_Indirect_Occlusion_NEW%20VERSION_COLOR.pdf), Activision Blizzard, Universidad de Zaragoza, I3A, 2016.
