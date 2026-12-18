-- Other mods may give every spider leg a collision mask; the drone must keep none.
data.raw["spider-leg"]["companion-leg"].collision_mask = {layers = {["companion-nothing"] = true}, not_colliding_with_itself = true}
