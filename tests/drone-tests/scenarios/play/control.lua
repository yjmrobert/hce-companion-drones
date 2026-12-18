-- Plays the drone mods with a real player: companions build, deconstruct and
-- fight; mining drones mine. A Lua error in a mod fails the run by itself.
local fails, checks = {}, 0
local function check(ok, msg)
  checks = checks + 1
  log("[drone-test] " .. (ok and "PASS " or "FAIL ") .. msg)
  if not ok then fails[#fails + 1] = msg end
end
local has_mining = script.active_mods["Mining_Drones"] ~= nil
local steps = {}

steps[5] = function(p)
  local s = p.surface
  s.request_to_generate_chunks({0, 0}, 4); s.force_generate_chunk_requests()
  local tiles = {}
  for x = -64, 64 do for y = -64, 64 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end end
  s.set_tiles(tiles)
  for _, e in pairs(s.find_entities_filtered{area = {{-64, -64}, {64, 64}}}) do
    if e.valid and e.type ~= "character" and not e.name:find("companion", 1, true) and e.type ~= "sticker" then e.destroy() end
  end
  game.forces.enemy.set_evolution_factor(0, s)
  game.map_settings.enemy_expansion.enabled = false
end
steps[10] = function(p)
  check(p.surface.count_entities_filtered{name = "companion"} == 2, "a new player gets two companions")
  check(p.is_shortcut_available("companion-construction-toggle") and p.is_shortcut_toggled("companion-construction-toggle"), "construction shortcut is on")
  check(p.is_shortcut_available("companion-attack-toggle") and p.is_shortcut_toggled("companion-attack-toggle"), "attack shortcut is on")
  p.insert{name = "iron-chest", count = 10}; p.insert{name = "coal", count = 50}
  for i = 0, 3 do p.surface.create_entity{name = "entity-ghost", inner_name = "iron-chest", position = {8 + i, 8}, force = p.force, raise_built = true} end
end
steps[900] = function(p)
  local n = p.surface.count_entities_filtered{name = "iron-chest", area = {{7, 7}, {13, 9}}}
  check(n == 4, "companions built four ghosts from the player's items (" .. n .. ")")
  check(p.get_item_count("iron-chest") == 6, "four chests left the player's inventory (" .. p.get_item_count("iron-chest") .. " left)")
  for _, e in pairs(p.surface.find_entities_filtered{name = "iron-chest", area = {{7, 7}, {13, 9}}}) do e.order_deconstruction(p.force, p) end
end
steps[1800] = function(p)
  local n = p.surface.count_entities_filtered{name = "iron-chest", area = {{7, 7}, {13, 9}}}
  check(n == 0, "companions deconstructed the chests (" .. n .. " left)")
  for _, c in pairs(p.surface.find_entities_filtered{name = "companion"}) do
    log("[drone-test] companion trunk=" .. serpent.line(c.get_inventory(defines.inventory.spider_trunk).get_contents()) .. " dist=" .. math.floor(((c.position.x-p.position.x)^2+(c.position.y-p.position.y)^2)^0.5) .. " active=" .. tostring(c.active))
  end
  log("[drone-test] robots=" .. p.surface.count_entities_filtered{type = "construction-robot"} .. " ground=" .. p.surface.count_entities_filtered{type = "item-entity"} .. " trash=" .. serpent.line(p.get_inventory(defines.inventory.character_trash).get_contents()))
  check(p.get_item_count("iron-chest") == 10, "the chests came back to the player (" .. p.get_item_count("iron-chest") .. ")")
  for i = 1, 3 do p.surface.create_entity{name = "small-biter", position = {-14, -10 - i}, force = "enemy"} end
end
steps[2700] = function(p)
  local n = p.surface.count_entities_filtered{name = "small-biter", force = "enemy", area = {{-64, -64}, {64, 64}}}
  check(n == 0, "companions killed the biters (" .. n .. " left)")
  check(p.character and p.character.valid, "the player survived")
  if has_mining then
    for x = 30, 40 do for y = -5, 5 do p.surface.create_entity{name = "iron-ore", position = {x, y}, amount = 5000} end end
    -- The depot faces north by default, so its drones leave from the top; put the ore there.
    for x = 16, 26 do for y = -22, -12 do p.surface.create_entity{name = "iron-ore", position = {x, y}, amount = 5000} end end
    local depot = p.surface.create_entity{name = "mining-depot", position = {21, -6}, force = p.force, raise_built = true}
    check(depot ~= nil, "mining depot placed")
    if depot then
      depot.set_recipe("mine-iron-ore")
      depot.insert{name = "mining-drone", count = 10}
      steps.depot = depot
    end
  end
end
steps[6300] = function(p)
  if has_mining and steps.depot and steps.depot.valid then
    local d = steps.depot
    local ore = d.get_output_inventory().get_item_count("iron-ore")
    local drones = p.surface.count_entities_filtered{name = "mining-drone"} 
    log("[drone-test] depot ore=" .. ore .. " drones out=" .. drones .. " recipe=" .. tostring(d.get_recipe() and d.get_recipe().name))
    check(ore > 0, "mining drones brought iron ore to the depot (" .. ore .. ")")
  end
  check(p.surface.count_entities_filtered{name = "companion"} == 2, "both companions are still alive")
  -- With Hive Commander, a player who joins the hive must lose their companions.
  if game.forces.hivemind then p.force = game.forces.hivemind end
end
steps[6400] = function(p)
  if game.forces.hivemind then
    local n = p.surface.count_entities_filtered{name = "companion"}
    check(n == 0, "a hive player has no companions (" .. n .. ")")
    check(not p.is_shortcut_available("companion-construction-toggle"), "a hive player has no companion shortcuts")
  end
  script.finish_test(#fails == 0 and checks > 0)
end

script.on_event(defines.events.on_tick, function()
  local p = game.players[1]
  if not p then return end
  if game.tick > 900 and game.tick < 1800 and game.tick % 150 == 0 then
    for _, c in pairs(p.surface.find_entities_filtered{name = "companion"}) do
      log("[drone-test] t=" .. game.tick .. " C" .. c.unit_number .. " pos=" .. serpent.line(c.position) .. " dest=" .. serpent.line(c.autopilot_destination) .. " follow=" .. tostring(c.follow_target and c.follow_target.name) .. " speed=" .. c.speed .. " burning=" .. tostring(c.burner.currently_burning and c.burner.currently_burning.name.name) .. " heat=" .. c.burner.remaining_burning_fuel .. " fuel=" .. serpent.line(c.burner.inventory.get_contents()) .. " stickers=" .. #(c.stickers or {}) .. " robots=" .. (c.logistic_network and c.logistic_network.all_construction_robots or -1) .. "/" .. (c.logistic_network and c.logistic_network.available_construction_robots or -1) .. " ply=" .. serpent.line(p.position))
    end
    for _, r in pairs(p.surface.find_entities_filtered{type = "construction-robot"}) do
      local c = p.surface.find_entities_filtered{name = "companion", position = r.position, radius = 50, limit = 1}[1]
      log("[drone-test] t=" .. game.tick .. " robot at " .. serpent.line(r.position) .. " energy=" .. r.energy .. " cargo=" .. serpent.line(r.get_inventory(defines.inventory.robot_cargo).get_contents()) .. " net=" .. tostring(r.logistic_network and r.logistic_network.valid) .. " companion at " .. serpent.line(c and c.position))
    end
  end
  local f = steps[game.tick]
  if f then f(p) end
end)
