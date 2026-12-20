// The radios QuadDeck draws, as lists of parts at positions in the 2D drawing's units (radio.svg: 1100 x 1180, y down;
// the TX15 body is 1000 wide, 1 unit = 0.178 mm). Every part is optional. Drawn by radio2d.js.
// RadioMaster TX15: measured off the 2D drawing; depth and grips from photos of the radio's side
export const TX15 = {
  name: 'RadioMaster TX15', board: 'tx15',
  body: { x0: 50, x1: 1050, top: 250, bottom: 1148, rTop: 130, rBottom: 210, depth: 260, grips: true },
  antenna: { post: [486, 614, 100, 262], bar: [159, 941, 24, 110] },
  // [x, y, tilt in the drawing, positions]
  toggles: { SA: [132, 348, -24, 3], SB: [248, 324, 0, 3], SC: [852, 324, 0, 3], SD: [968, 348, 24, 3] },
  shoulders: { SE: 220, SF: 880 },
  dials: { S1: [392, 317], S2: [708, 317] }, dialBar: [336, 282, 764, 352],
  speaker: [550, 440, 86, 38], badge: 'TX15',
  gimbals: [[270, 578], [830, 578]],
  // LED rings as lights.lua: 0-9 right ring from 190°, 10-19 left ring from 10°, clockwise; 20-25 buttons 1-6
  rings: { r: 134, list: [{ g: 1, first: 0, at: 190 }, { g: 0, first: 10, at: 10 }] },
  keys6: { xs: [384, 440, 496, 604, 660, 716], y: 772, first: 20 },
  power: [550, 574],
  trims: [[482, 672, 'v'], [618, 672, 'v'], [268, 772, 'h'], [832, 772, 'h']],
  loop: [550, 706],
  round: { SYS: [146, 770], MDL: [954, 770] },
  pills: { RTN: [253, 864], 'PAGE>': [253, 922], 'PAGE<': [253, 980], TELE: [253, 1038] },
  wheel: [846, 954, 252],
  screen: { x: 550, y: 964, w: 428, h: 296, lcd: [400, 267] },
  labels: [['SA', 182, 300], ['SB', 300, 290], ['SC', 800, 290], ['SD', 918, 300], ['S1', 440, 322], ['S2', 660, 322],
    ['T3', 446, 700], ['T2', 656, 700], ['T4', 322, 782], ['T1', 778, 782],
    ['1', 384, 746], ['2', 440, 746], ['3', 496, 746], ['4', 604, 746], ['5', 660, 746], ['6', 716, 746]],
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

