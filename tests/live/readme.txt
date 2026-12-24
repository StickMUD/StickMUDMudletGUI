# The three pictures of the README, all of one scene: Balanced and Quiet by night, Full by day. For 1440x900. The names are made up.
do uninstallPackage("generic_mapper")
lua rooms.lua
gmcp Char.Name {"name": "Rowena", "fullname": "Rowena"}
gmcp Char.Status {"name": "Rowena", "fullname": "Rowena", "race": "elf", "gender": "female", "level": 60, "class": "mage", "title": "the Weaver of Storms", "align": "Good", "xp": 900000000, "nl": 2050000, "qp": 412, "gold": 1204, "bank": 35000, "session_rooms": 124, "dead": "No", "hunger": "No", "incentive_eligible": "No"}
gmcp Char.Vitals {"hp": 312, "maxhp": 400, "sp": 205, "maxsp": 260, "fp": 181, "maxfp": 190, "nl": 2050000, "enemy": "None", "enemyhealth": "0"}
gmcp Char.Stats {"con": 18, "int": 21, "dex": 15, "str": 12}
gmcp Char.MaxStats {"maxcon": 18, "maxint": 21, "maxdex": 15, "maxstr": 12}
gmcp Game.Players.List [{"name": "rowena", "level": 60, "race": "elf", "guild": "mage", "gender": "female", "coder": 0, "afk": 0, "opt_in_pk": 0, "exprate_hour": 812000}, {"name": "bob", "level": 88, "race": "half-elf", "guild": "druid", "gender": "male", "coder": 0, "afk": 0, "opt_in_pk": 0, "exprate_hour": 1200345}, {"name": "orin", "level": 61, "race": "dwarf", "guild": "fighter", "gender": "male", "coder": 0, "afk": 1, "opt_in_pk": 0, "exprate_hour": 0}, {"name": "mira", "level": 47, "race": "tiefling", "guild": "healer", "gender": "female", "coder": 0, "afk": 0, "opt_in_pk": 1, "exprate_hour": 0}, {"name": "jord", "level": 40, "race": "half-orc", "guild": "necromancer", "gender": "male", "coder": 0, "afk": 1, "opt_in_pk": 1, "exprate_hour": 0}, {"name": "rina", "level": 29, "race": "human", "guild": "druid", "gender": "female", "coder": 0, "afk": 0, "opt_in_pk": 0, "exprate_hour": 0}, {"name": "tam", "level": 3, "race": "hobbit", "guild": "none", "gender": "male", "coder": 0, "afk": 0, "opt_in_pk": 0, "exprate_hour": 0}, {"name": "veda", "level": 54, "race": "aasimar", "guild": "priest", "gender": "female", "coder": 0, "afk": 0, "opt_in_pk": 0, "exprate_hour": 0}, {"name": "ulf", "level": 23, "race": "giant", "guild": "fighter", "gender": "male", "coder": 0, "afk": 0, "opt_in_pk": 0, "exprate_hour": 0}, {"name": "silvana", "level": 123, "race": "dark elf", "guild": "necromancer", "gender": "female", "coder": 0, "afk": 1, "opt_in_pk": 1, "exprate_hour": 0}, {"name": "bramblefoot", "level": 212, "race": "deep gnome", "guild": "psionicist", "gender": "male", "coder": 0, "afk": 0, "opt_in_pk": 1, "exprate_hour": 0}, {"name": "ky", "level": 5, "race": "gnome", "guild": "thief", "gender": "female", "coder": 0, "afk": 0, "opt_in_pk": 0, "exprate_hour": 0}]
gmcp Comm.Channel.List [{"name": "newbie", "caption": "Newbie channel", "command": "newbie"}, {"name": "mage", "caption": "Mage guild channel", "command": "mage"}, {"name": "chat", "caption": "Chat channel", "command": "chat"}]
gmcp Room.Info {"num": 108, "name": "Myth Street", "area": "City of Eidolon", "environment": "City", "details": ["shop"], "exits": {"north": 113, "east": 109, "south": 103}}
gmcp Comm.Channel.Text {"channel": "newbie", "talker": "tam", "text": "[Newbie Tam] how do I sell all of this?"}
gmcp Comm.Channel.Text {"channel": "newbie", "talker": "orin", "text": "[Newbie Orin] find a shop, then type sell all"}
gmcp Comm.Channel.Text {"channel": "mage", "talker": "veda", "text": "[Mage] Veda: the tower is open again"}
gmcp Comm.Channel.Text {"channel": "chat", "talker": "jord", "text": "{CHAT} Jord: anyone for the boss in Darkhill?"}
gmcp Comm.Channel.Text {"channel": "chat", "talker": "mira", "text": "{CHAT} Mira: two minutes, selling first"}
gmcp Comm.Channel.Text {"channel": "Tell", "talker": 0, "text": "Bob tells you: meet me at the bank, I have your staff."}
gmcp Comm.Channel.Text {"channel": "Tell", "talker": 0, "text": "You tell Bob: on my way"}
gmcp Comm.Channel.Text {"channel": "Local", "talker": 0, "text": "Silas says: the lamp is broken"}
gmcp Char.Vitals {"hp": 312, "maxhp": 400, "sp": 205, "maxsp": 260, "fp": 181, "maxfp": 190, "nl": 2050000, "enemy": "Wraith", "enemyhealth": "in bad shape"}
gmcp Char.Abilities.Add {"name": "ironmind", "monitor": {"id": "000000000000000000000000000000000000a003", "expires": 120, "warn": 0}}
gmcp Char.Abilities.Add {"name": "stillpoint", "monitor": {"id": "000000000000000000000000000000000000a004", "expires": -1, "warn": 0}}
# Mudlet installs a mapper of its own that prints a guide, so that has to be over.
wait 5
do centerview(108) clearWindow()
text Myth Street
text Lanterns sway over the wet stones of Myth Street. A shop with a crooked door leans
text against its neighbor, and a cold wind comes down from the hill in the north.
text The obvious exits are north, east and south.
text A pale wraith.
text Bob the druid.
text 
text You raise your staff, and a bolt of blue light strikes the wraith.
text The wraith wails and claws at the air.
text Bob calls the roots out of the ground, and they close around the wraith.
wait 2
shot balanced
do StickMUD.layout.setMode("quiet")
wait 1
shot quiet
do StickMUD.layout.setMode("full")
wait 1
shot full
