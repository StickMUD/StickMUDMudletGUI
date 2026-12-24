local now = getEpoch()
StickMUD.state.room.realm = "spirit"
StickMUD.bus.emit("room")
StickMUD.state.effects = {
  { id = "a", name = "Poisoned", kind = "affliction" },
  { id = "b", name = "Shadow", kind = "defense", ends = now + 130 },
  { id = "c", name = "Swift", kind = "buff", ends = now + 45 },
  { id = "d", name = "Fire ward", kind = "buff" }, { id = "e", name = "Backstab", kind = "cooldown", ends = now + 9 },
}
StickMUD.bus.emit("effects")
StickMUD.state.vitals.enemy = { name = "Wraith", phrase = "in bad shape", percent = 20 }
StickMUD.bus.emit("enemy")
return StickMUD.theme.accent
