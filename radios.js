// The radios QuadDeck draws, as lists of parts at positions in the 2D drawing's units (radio.svg: 1100 x 1180, y down;
// the TX15 body is 1000 wide, 1 unit = 0.178 mm). Every part is optional. Drawn by radio2d.js.
// RadioMaster TX15: measured off the 2D drawing; depth and grips from photos of the radio's side
export const TX15 = {
  name: 'RadioMaster TX15', board: 'tx15',
  // measured off RadioMaster's front diagram: 1 px there = 1.2255 units here; the outline from its traced silhouette
  body: { x0: 50, x1: 1050, top: 250, bottom: 1167, rTop: 160, ryTop: 196, rBottom: 232, depth: 260, grips: true },
  seams: ['M126 608C150 804 175 1012 261 1165', 'M974 608C950 804 925 1012 839 1165'],
  antenna: { post: [486, 614, 100, 262], bar: [159, 941, 24, 110] },
  // [x, y, tilt in the drawing, positions]
  toggles: { SA: [152, 357, -24, 3], SB: [263, 326, 0, 3], SC: [837, 326, 0, 3], SD: [948, 357, 24, 3] },
  shoulders: { SE: 220, SF: 880 },
  dials: { S1: [409, 332], S2: [691, 332] }, dialBar: [366, 289, 734, 375],
  speaker: [549, 455, 92, 37], badge: 'TX15',
  gimbals: [[286, 571], [814, 571]], gimbal: { pocket: 137, plate: [233, 214], slot: [190, 86] },
  // LED rings as lights.lua: 0-9 right ring from 190°, 10-19 left ring from 10°, clockwise; 20-25 buttons 1-6
  rings: { r: 129, list: [{ g: 1, first: 0, at: 190 }, { g: 0, first: 10, at: 10 }] },
  keys6: { xs: [383, 437, 494, 606, 663, 717], y: 779, first: 20 },
  power: [549, 577],
  trims: [[485, 675, 'v'], [615, 675, 'v'], [265, 785, 'h'], [835, 785, 'h']],
  loop: [549, 706],
  round: { SYS: [150, 779], MDL: [950, 779] },
  pills: { RTN: [249, 871], 'PAGE>': [249, 926], 'PAGE<': [249, 984], TELE: [249, 1040] },
  wheel: [852, 970, 257],
  screen: { x: 548, y: 969, w: 429, h: 282, lcd: [400, 262] },
  labels: [['SA', 200, 318], ['SB', 308, 300], ['SC', 792, 300], ['SD', 900, 318], ['S1', 452, 337], ['S2', 648, 337],
    ['T3', 449, 700], ['T2', 651, 700], ['T4', 315, 795], ['T1', 785, 795],
    ['1', 383, 752], ['2', 437, 752], ['3', 494, 752], ['4', 606, 752], ['5', 663, 752], ['6', 717, 752]],
};

// RadioMaster Boxer (draft): switches from EdgeTX hw_defs (SA/SD 2-pos, SB/SC 3-pos on the front, SE latching / SF
// momentary on the shoulders), 235 mm wide (1 px = 0.178 mm, as the TX15); the layout is from photos, not measured
export const BOXER = {
  name: 'RadioMaster Boxer', board: 'boxer',
  body: { x0: -110, x1: 1210, top: 250, bottom: 1060, rTop: 210, rBottom: 330, depth: 300, grips: true },
  antenna: { post: [500, 600, 150, 262], bar: [330, 770, 96, 156] },
  toggles: { SA: [120, 338, -22, 2], SB: [236, 306, -8, 3], SC: [864, 306, 8, 3], SD: [980, 338, 22, 2] },
  shoulders: { SE: 150, SF: 950 },
  dials: { S1: [420, 330], S2: [680, 330] },
  gimbals: [[140, 640], [960, 640]],
  power: [550, 900],
  trims: [[322, 640, 'v'], [778, 640, 'v'], [140, 845, 'h'], [960, 845, 'h']],
  round: { SYS: [430, 640], MDL: [670, 640] },
  pills: { RTN: [450, 720], PAGE: [650, 720], TELE: [550, 785] },
  wheel: [550, 640, 120],
  screen: { x: 550, y: 480, w: 330, h: 180, lcd: [300, 150], mono: '#b9c6c0' },
  labels: [['SA', 170, 352], ['SB', 286, 320], ['SC', 814, 320], ['SD', 930, 352], ['S1', 420, 290], ['S2', 680, 290],
    ['SE', 150, 228], ['SF', 950, 228]],
};

