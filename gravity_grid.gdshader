shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 gravity_wells[16]; // xyz = world position, w = pull strength
uniform int well_count = 0;

uniform vec4 grid_color : source_color = vec4(0.1, 0.55, 1.0, 0.35);
uniform vec4 well_color : source_color = vec4(1.0, 0.45, 0.1, 0.95);
uniform float fade_distance = 120.0;

varying float camera_dist;
varying float warp_intensity;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 total_offset = vec3(0.0);
	warp_intensity = 0.0;
	
	for (int i = 0; i < well_count; i++) {
		vec3 well_pos = gravity_wells[i].xyz;
		float mass = gravity_wells[i].w;
		
		vec3 to_well = well_pos - world_pos;
		float dist = length(to_well);
		
		if (dist > 0.01 && mass > 0.0) {
			vec3 dir = to_well / dist;
			
			// Radius scales smoothly with mass (Mass 100 -> ~5u radius, Mass 10000 -> ~50u radius)
			float influence_radius = sqrt(mass) * 0.5;
			float falloff = exp(-(dist * dist) / (2.0 * influence_radius * influence_radius));
			
			// Pinch lines strongly toward the center of the mass
			float pull = dist * 0.85 * falloff;
			total_offset += dir * pull;
			
			warp_intensity = max(warp_intensity, falloff);
		}
	}
	
	world_pos += total_offset;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world_pos, 1.0)).xyz;
	
	camera_dist = length(INV_VIEW_MATRIX[3].xyz - world_pos);
}

void fragment() {
	float alpha_fade = clamp(1.0 - (camera_dist / fade_distance), 0.0, 1.0);
	
	// Blend from normal blue grid to glowing orange/gold where lines are bent
	vec4 final_color = mix(grid_color, well_color, warp_intensity);
	
	ALBEDO = final_color.rgb;
	ALPHA = final_color.a * alpha_fade;
}
