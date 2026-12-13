# ui_vk

[ferrebar/ui-vk](https://pkg.ferron-lang.dev/@ferrebar/ui-vk) · `anvil add ferrebar/ui-vk`

A Vulkan painter for Ferron's [UI scene](https://github.com/ferrebar/ui/blob/main/src/scene.fer). It records
into the host's command buffer. The package has no window, queue submission
or event loop.

![Lumen, the live shader gallery rendered by ui_vk](examples/gallery/lumen.png)

## Edit a shader live

The [Lumen example](examples/gallery/src/main.fer) uses one material for
a large preview and three individually parameterized thumbnails. A shared
clock drives the shader. The text uses the same glyph atlas as desktop UI.

Use Ferron 0.11.0-alpha.5 and a Vulkan driver. For the gallery, also install
GLFW, the [ui_text](https://github.com/ferrebar/ui-text/blob/main/README.md) dependencies, `slangc` and
`spirv-val` from SPIRV-Tools.

```sh
cd examples/gallery
anvil build --release --locked
target/gallery
target/gallery --capture preview.png
target/gallery --frames 60
```

Click a thumbnail or press left/right to switch palettes. Space toggles
playback and Escape exits. Edit [sky.slang](examples/gallery/sky.slang)
and save it while the window is open. Try `float moonRadius = 0.16;` or
`float speed = 0.8;`. The example checks the file every 250 ms. A successful
edit changes the revision counter. Syntax errors print a line number and
leave the last good revision visible. A broken or missing source on startup
selects the embedded `sky.spv`, revision zero. To edit a scratch copy, run
`target/gallery --source scratch.slang`.

## Integrate with an existing pass

Add the packages that your application imports.

```toml
[dependencies]
ui_vk = { package = "ferrebar/ui-vk", version = "^0.2.0" }
ui = { package = "ferrebar/ui", version = "^0.1.0" }
draw = { package = "ferrebar/draw", version = "^0.1.0" }
vulkan = { package = "ferron-lang/vulkan", version = "^0.2.2" }
```

Create the painter once per device and compatible render pass. Use one
sRGB RGBA8 or BGRA8 color attachment in subpass 0 and one sample. An
optional depth attachment can remain bound. UI disables depth tests and
writes. The host pass must outlive all material installs. Both the host
and isolated color-only passes get compatible pipeline variants.
The host supplies the actual attachment format. The painter rejects an
unsupported format. It cannot inspect a foreign pass for consistency.
A swapchain format change needs a new painter. A size change only requires
matching scene and framebuffer dimensions.

```fer
// Own this across frames. images is a List[Rgba].
var painter = Painter.new(device, pass, format, 2, 4096, images)?

// After waiting for the frame slot, begin recording cmd outside the pass.
let frame = painter.prepare(device, cmd, slot, scene, width, height, seconds)?
cmd.begin_render_pass(pass, framebuffer, clears)
// Record game draws first.
painter.record(cmd, frame)?
cmd.end_render_pass()
// End and successfully submit cmd before acknowledging the uploads.
painter.submitted(frame)?
```

- Use the frame slot for `prepare`, the acquired image index for the
  framebuffer. Wait for the last submission using a slot before preparing
  it again. Keep the painter and imported resources alive until completion.
  Reusing a slot invalidates its old `Prepared`. Recording checks the
  painter, command buffer and slot generation.
- `prepare` checks resources and capacity before emitting commands. It
  writes the mapped instance buffer, uploads changed pages and renders
  isolated groups. `record` binds viewport, scissor, pipeline, descriptors
  and vertex buffer. Rebind those if drawing anything after the UI.
- `submitted` is optional. Skip it on abort and discard the command buffer.
  The next prepare of this slot reissues unacknowledged uploads. Replacing
  an image with `set_image(id, rgba)` affects future preparations. Append
  at the next 1-based ID. ID 0 is white. Update each modified atlas page
  according to its revision. A change replaces a whole page per slot.
- `Prepared` reports total `draws`, `instances`, `uploaded_bytes`,
  `image_uploads`, `layer_bytes`, `layer_passes` and `fallbacks`.
  `animated` requests a redraw while a clock-dependent material intersects
  a nonempty scissor with positive opacity. It ignores occlusion by later draws.
  `record` returns just the host pass draw count. Adjacent instances
  sharing target, shader, scissor and texture batch together. Overlapping
  A/B/A draws remain in their original order.

## Display host GPU images

Call `painter.import_image(device, id, view)?` to put a borrowed
`vulkan.image.ImageView` at an existing texture ID or the next consecutive
ID. Use the same device and a single-sample, filterable 2D color view.
Use an sRGB view for encoded RGB or a linear view for linear RGB.
The fragment shader expects straight alpha. For example, display the left
half of a game preview in a widget.

```fer
painter.import_image(device, 1, preview_view)?
var preview = Primitive.new(widget_rect, white)
preview.kind = Kind.Image
preview.texture = 1
preview.uv = Rect.new(0.0f32, 0.0f32, 0.5f32, 1.0f32)
scene.add(preview)
```

The host synchronizes prior writes for fragment reads and transitions the
image to `ShaderReadOnlyOptimal` **before prepare**. The painter records no
upload, barrier or ownership transfer for this view. Do not use the active
color attachment. Keep the view, image and bound memory alive until the ID
is replaced or the painter closes, and all frames using the original have
finished. Replacing an ID between prepare and record leaves the prepared
binding intact. Subsequent prepares use the new descriptor. IDs can switch
between CPU images and GPU views. The [readback test](src/tests.fer)
exercises flipped UVs, overlapping submissions and both replacement paths.

## Colors, clips and isolated layers

Colors use straight linear RGB and alpha. RGBA8 images use straight alpha
and sRGB color. The shader reads glyph coverage only from the linear alpha
channel. Built-ins and custom materials output premultiplied linear color
to a source-over blend with ONE and ONE_MINUS_SRC_ALPHA for both channels.
Layer textures already contain premultiplied data.

The vertex stage uses 16 vec4 attributes per instance, 256 bytes total.
Rounded rectangles use derivative-based edge coverage, a top-to-bottom
gradient and an inset border. A transparent fill with an opaque border is
a focus ring. Shadows use a soft signed-distance falloff. A rounded shape
does not clip its siblings. Use `push_clip` or `push_mask` and matching
`pop_clip` calls. Up to four curved masks can intersect. More return an
explicit error before recording.

`scene.begin_layer(rect, opacity, blur)` clips children to the declared
content bounds and composites them once at `end_layer()`. Blur uses a
separable Gaussian with sigma in framebuffer pixels (0 through 32), with
three sigma of filter padding cropped to the parent clip. Finite radii
above 32 px saturate at that limit after DPI scaling, including shadows
and backdrops. Negative or non-finite values fail preflight. Nested layers
render inside out. A blurred group needs two targets. The final vertical
pass composites into the parent. Capacity includes one instance per
composite plus one per horizontal pass.

`painter.set_layer_budget(bytes)` limits retained color image allocations
per slot, initially 32 MiB. Matching target dimensions reuse allocations.
The planner checks pixel cost first, then checks driver allocation sizes
before recording. Over-budget groups flatten into the parent, lose blur
and apply opacity to each child, so overlaps may differ. An allocation
alignment overrun or device memory exhaustion during layer allocation
falls back to the flat plan for the frame. Other driver errors propagate. The budget excludes ordinary
textures, staging buffers, vertex buffers and driver metadata.

For `Kind.Backdrop` supply a separate, full-viewport copy of the background
using `prepare_with_backdrop(..., seconds, image_view)`. Make it sampleable,
straight-alpha and in `ShaderReadOnlyOptimal` before calling. Preserve it
until the slot completes. An explicit positive texture ID instead selects
a registered full-viewport image. The copy is cropped with filter padding
and blurred before the UI pass. With no copy or insufficient budget, the
primitive's color is its solid fallback. Never sample an active attachment.

## Material ABI v1

Material 1 is the built-in meter. Pass its normalized level in `params[0]`.
To register custom material 2, compile a trusted local function body and
install only on success, as in `Studio.reload` in the gallery.

```fer
let spec = MaterialSpec.new(true)
let material = Material.compile(env.fs, env.process, "pulse.slang", source, spec)?
painter.install(device, 2, material)?
```

Compilation errors are diagnostic strings. Pipeline creation errors are
`VulkanError`. The gallery handles these separately. Set `primitive.kind`
to `Kind.Material`, `primitive.material` to 2, and provide up to 16 finite
f32 parameters, zero-filled to four vec4s at instance byte offsets
112, 128, 144 and 160. Only materials declaring a clock receive the
supplied f32 time in seconds. All others receive zero.

```slang
// Local UV, sampled texel, straight tint, pixel size and seconds are in scope.
float phase = 6.283185 * uv.x + seconds * params[0].x;
return float4(tint.rgb * texel.rgb, tint.a * (0.6 + 0.4 * cos(phase)));
```

The [wrapper](shaders/ui.frag.slang) supplies a fragment `main`, set 0 binding 0
sampler2D, coverage, alpha conversion and one float4 output. Live bodies are
straight-line Slang statements without braces, preprocessor directives or
block comments. `Material.load` accepts an already compiled fragment. Both
paths run `spirv-val` and check the entry point, descriptor and varying
types, locations, flat interpolation, output and declared offsets.
Use only trusted shader code. Validation cannot establish shader safety
or enforce artistic behavior. Pipeline replacement happens between
preparations. Slots pin prior pipeline indices and revisions are recycled
only when no slot references them.

## Verify and rebuild

```sh
anvil fmt --check
anvil check --locked
anvil test --locked
shaders/build
```

The tests render offscreen, compare pixels including meter levels 0/50/100%,
exercise rejected shader replacements and keep earlier submissions alive
during texture and pipeline replacement. They require `slangc`, `spirv-val`
and a Vulkan driver, including software Vulkan such as lavapipe. The
checked-in built-ins run without compiler tools. The gallery also validates
its bundled fallback at startup. Regenerate that fallback after choosing
a new default body.

```sh
tmp=$(mktemp --suffix=.slang)
{ cat shaders/ui.frag.slang examples/gallery/sky.slang; echo '}'; } > "$tmp"
slangc "$tmp" -target spirv -emit-spirv-directly -matrix-layout-column-major -O3 -entry main -stage fragment -o examples/gallery/sky.spv
rm -f "$tmp"
spirv-val --target-env vulkan1.3 examples/gallery/sky.spv
```
