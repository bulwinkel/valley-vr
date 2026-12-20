shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Each viewport renders one optical centre. A transparent viewport draws the controls
// once. This pass projects that texture into each eye.
uniform sampler2D controls : filter_linear, repeat_disable;
uniform sampler2D left_view : filter_linear, repeat_disable;
uniform sampler2D right_view : filter_linear, repeat_disable;
uniform vec2 display_mm;
uniform float spacing_mm;
uniform float focal_mm;
uniform float curve;
uniform float panel_width;
uniform float half_fov_tan;
uniform bool setup;

void fragment() {
	float side = UV.x < 0.5 ? -1.0 : 1.0;
	vec2 offset = (UV - 0.5) * display_mm - vec2(side * spacing_mm * 0.5, 0.0);
	vec2 ray = offset / focal_mm;
	float r2 = dot(ray, ray);
	ray *= 1.0 + curve * r2 * (1.0 + 0.5 * r2);
	vec2 uv = 0.5 + ray / (2.0 * half_fov_tan);
	float edge = max(abs(ray.x), abs(ray.y)) / half_fov_tan;
	float window = (1.0 - smoothstep(0.94, 1.0, edge)) * (1.0 - smoothstep(1.04, 1.18, length(ray)));
	vec3 rgb = vec3(0.0);
	if (window > 0.0) {
		if (!setup) {
			rgb = side < 0.0 ? texture(left_view, uv).rgb : texture(right_view, uv).rgb;
			// Place the controller panel 2.4 m ahead of the viewer.
			ray.x += side * spacing_mm * 0.0005 / 2.4;
		} else {
			rgb = vec3(0.035, 0.07, 0.14);
		}
		vec2 panel = 0.5 + ray * vec2(1.0, display_mm.x / display_mm.y) / panel_width;
		if (all(greaterThanEqual(panel, vec2(0.0))) && all(lessThanEqual(panel, vec2(1.0)))) {
			vec4 ui = texture(controls, panel);
			rgb = ui.rgb + rgb * (1.0 - ui.a);
		}
	}
	COLOR = vec4(rgb * window, 1.0);
}
