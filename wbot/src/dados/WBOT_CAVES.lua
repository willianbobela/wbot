-- ===== WBOT_CAVES (gerado por ferramentas/evtool/wbot_caves.py, dados do client oficial; nao editar) =====
-- WBOT_CAVES[cena da cave] = {{id do link (= cena), tipo do NPC de entrada, nome, mapa, x, y}, ...}
-- WBOT_CAVES_SAIDA[cena da cave] = {{tipo do NPC de saida, nome, x, y}, ...} (dentro da cave)
WBOT_CAVES = {
  [2] = {{2, 165, "Elite Ghost Captain", 1, -172, -208}},
  [3] = {{3, 278, "Elite Axe Monk Soldier ", 1, -343, -287}},
  [4] = {{4, 4335, "Skull Herald", 1, -1206, -1997}},
  [5] = {{5, 404, "Ancient Rattan", 1, -211, -825}},
  [6] = {{6, 3130, "Monk Prentice", 1, 397, 1151}},
  [7] = {{7, 3324, "Fairy Prentice", 1, 391, 1154}},
  [8] = {{8, 4484, "Skull Herald", 1, 1396, -635}},
  [10] = {{10, 4669, "Scrapped Machine Man", 1, -349, -904}},
  [13] = {{13, 4777, "Seven Stars Stage Child", 1, 2711, -453}},
  [15] = {{15, 4848, "Spider Catacomb Child", 1, 2402, -412}},
  [16] = {{16, 4938, "Sir Moon Dragon", 17, 1512, 1756}},
  [18] = {{18, 5146, "", 17, 1655, 1014}},
  [19] = {{19, 41, "White Cloud Master", 1, 397, 185}},
  [20] = {{20, 5543, "Hollow Swordsman", 1, -809, -42}},
  [22] = {{22, 5676, "Teleport Priest", 1, -1506, -137}},
  [23] = {{23, 5694, "Ghost Flame", 1, -1762, 226}},
  [26] = {{26, 2876, "Elite Ghost Captain", 1, -172, -208}},
  [30] = {{30, 427, "Silver Bearded Slaver", 17, 315, 1427}, {30, 8895, "Silver Bearded Slaver", 17, 321, 1433}, {30, 8637, "Silver Bearded Slaver", 17, 321, 1433}},
  [34] = {{34, 9400, "Lotus Treasure Light", 17, 1428, 794}},
  [33] = {{33, 11096, "Entrance of Devil Realm", 32, 506, 514}},   -- v2.30: a mao (spawn em sfb055/axiuluodown)
  [44] = {{44, 9848, "", 56, -276, 2213}, {44, 538, "", 56, -276, 2213}},
  [45] = {{45, 1742, "Soul of Flood Dragon", 17, -715, 693}},
  [63] = {{63, 2455, "Entrance of Space Hole", 56, -57, 2705}},
  [67] = {{67, 2406, "Strange Hollow", 56, -537, 2611}},
  [68] = {{68, 2453, "Entrance of Gu Huang Forbidden Area", 56, -583, 2915}},
  [69] = {{69, 2556, "Gate of Sorcerer's Grave", 56, -644, 2931}},
  [73] = {{73, 1927, "Meteorolite Mountain Entrance", 56, -150, 2858}, {73, 1402, "Meteorolite Mountain Entrance", 56, -147, 2858}},
  [74] = {{74, 1927, "Meteorolite Mountain Entrance", 56, -150, 2858}, {74, 1402, "Meteorolite Mountain Entrance", 56, -147, 2858}},
  [75] = {{75, 31001, "table_npc_31001", 56, 351, 3012}},
}
WBOT_CAVES_SAIDA = {
  [2] = {{184, "Elite Ghost Captain", 472, -210}, {178, "Soul in Durance", 118, 201}},
  [3] = {{417, "Servant Child", 530, 121}, {279, "Elite Axe Monk Soldier ", 55, 30}},
  [4] = {{4334, "Skull Herald", 107, -195}},
  [5] = {{405, "Ancient Rattan", 36, -454}, {416, "Captured Child", 161, 231}},
  [6] = {{3129, "Monk Prentice", 53, 30}, {3129, "Monk Prentice", 110, 340}},
  [7] = {{3325, "Fairy Prentice", 138, 30}, {3325, "Fairy Prentice", 186, 465}},
  [8] = {{4483, "Skull Herald", 83, -397}, {4483, "Skull Herald", 430, 53}},
  [10] = {{4670, "Scrapped Machine Man", 97, 41}},
  [13] = {{4778, "Seven Stars Stage Child", 151, 58}},
  [15] = {{4847, "Spider Catacomb Child", 1512, -1480}},
  [16] = {{4939, "Sword Warrior", 417, 534}},
  [18] = {{5147, "Buddha Lotus", 210, 55}, {5147, "Buddha Lotus", 389, 600}},
  [19] = {{5333, "Floating Ghost", 680, 27}},
  [20] = {{5562, "Little Snow Fox", 729, 611}, {5544, "Puzzled Goblin", 696, 529}},
  [22] = {{5677, "Teleport Priest", 564, 1339}},
  [23] = {{5695, "Ghost Flame", -547, 1993}},
  [26] = {{2877, "Elite Ghost Captain", 807, -1505}},
  [30] = {{8638, "Justice League Member", 707, -1468}},
  [33] = {{3869, "Wuhua Guide", 472, 349}, {3869, "Wuhua Guide", 1406, 301}},
  [34] = {{9401, "Lotus Treasure Light", -97, 638}},
  [44] = {{8849, "", 718, -167}},
  [45] = {{1743, "Soul of Flood Dragon", 336, -850}, {1743, "Soul of Flood Dragon", 349, -71}, {1743, "Soul of Flood Dragon", 1196, -777}, {1743, "Soul of Flood Dragon", 1969, -904}},
  [73] = {{3564, "Meteorolite Mountain Teleporter", 4487, 1332}},
  [74] = {{3533, "Meteorolite Mountain Teleporter", 5969, 454}},
}
-- WBOT_CAVE_FALAR[cena] = {{quest, item, nome do item, tipo do NPC, nome do NPC, x, y}, ...}: falar com o
-- NPC (dentro da cave) com a quest ativa da o item (IA do servidor oficial, OnInteractive/defaulttalk)
WBOT_CAVE_FALAR = {
  [19] = {{1682, 5576, "Scout's Information", 5339, "Scout of Cloud Mountain", 668, 145}, {1682, 5577, "Spy's Information", 5340, "Monk Huian", 546, 95}, {1682, 5578, "Survivor's Letter", 5341, "Caravan Survivor", 567, 221}, {1682, 5579, "Caravan Seal", 5342, "Caravan Captain", 715, 218}},
}
-- WBOT_CAVE_NPCS[cena] = {{tipo, nome, x, y}, ...}: NPCs dentro da cave que recebem quest (entrega la dentro)
WBOT_CAVE_NPCS = {
  [2] = {{177, "Polluted Mushroom", 456, -185}, {180, "Snake Head Witch", 118, -149}},
  [3] = {{253, "Locked Up Examinee", 52, 208}},
  [4] = {{4349, "Forge", 122, 169}},
  [8] = {{4504, "Qiu Zhixian", 161, 70}},
  [34] = {{7317, "Wang Chen", -95, 645}, {7318, "Fa Zheng", -91, 642}, {7319, "Bai Ling", -103, 635}, {7320, "Cheng Fen", -89, 635}, {7321, "Feng Ming", -100, 631}, {7323, "Immortal Yellow Dragon", -99, 649}},
}
-- ===== fim WBOT_CAVES =====
