-- The special moments that the game tells of: the words and the icon of each, how many seconds it shows, and how many
-- wait at most. The MudForge interface takes this file as it is, so there is nothing in it but data.
StickMUD.momentData = {
  seconds = 3, atMost = 5,
  kinds = {
    level = { "You gained a level", "level" }, rank = { "You rose in rank", "rank" }, rip = { "You have died", "grave" },
    boom = { "Boom!", "boom" }, zombie = { "A zombie falls", "monster" }, trooper = { "A trooper falls", "helmet" },
    turkey = { "A turkey falls", "creature" }, werewolf = { "A werewolf falls", "creature" },
    snowflake_common = { "You caught a snowflake", "snowflake" },
    snowflake_special = { "You caught a rare snowflake", "snowflake" }, egg_white = { "You found an egg", "egg" },
    egg_colored = { "You found a painted egg", "egg" }, clover3 = { "You found a clover", "clover" },
    clover4 = { "You found a four-leaf clover", "clover" }, flag_white = { "You took the white flag", "flag" },
    flag_red = { "You took the red flag", "flag" }, flag_blue = { "You took the blue flag", "flag" },
    delivery = { "Package delivered", "parcel" },
  },
}
