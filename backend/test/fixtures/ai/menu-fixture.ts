import * as ExcelJS from 'exceljs';

/**
 * The "menu-2026.xlsx" of the Phase 11 exit test (docs/phase-11/PLAN.md, exit test 9), built in memory so no binary is
 * committed. 186 rows in 14 categories:
 *  - 10 rows are products that prisma/seed.ts creates for the default tenant (same names), with new prices: updates;
 *  - 4 rows have issues: two without any price, one with the price "N/A", one duplicate of an earlier row;
 *  - the other 172 are new.
 * Columns: Item Name, Category, Rate, Btl Rate, 30ml, 60ml, Veg/Non-Veg, Tax. Spirits carry 30ml / 60ml / Btl Rate,
 * everything else carries Rate.
 */
export const SHEET_NAME = 'Menu';
export const HEADERS = ['Item Name', 'Category', 'Rate', 'Btl Rate', '30ml', '60ml', 'Veg/Non-Veg', 'Tax'] as const;

export const EXPECTED = { new: 172, update: 10, needsInput: 4 };
export const EXPECTED_ROWS = 186;
export const EXPECTED_CATEGORIES = 14;
/** After "skip rows with issues": new + update. */
export const EXPECTED_APPLIED = 182;

export interface MenuRow {
  name: string;
  category: string;
  rate?: number | string;
  btlRate?: number | string;
  ml30?: number | string;
  ml60?: number | string;
  foodType?: 'Veg' | 'Non-Veg' | 'Egg';
  tax: 'GST 5%' | 'GST 18%' | 'VAT 20%';
}

/** Names of seeded products (prisma/seed.ts PRODUCT_DEFS) that the sheet updates. */
export const UPDATE_NAMES = [
  'House Whisky',
  'Single Malt 12Y',
  'Premium Lager 650 ml',
  'Classic Mojito',
  'Old Fashioned',
  'House Red Wine',
  'Virgin Mojito',
  'Cola',
  'Chicken Biryani',
  'Paneer Butter Masala',
] as const;

type Spirit = [name: string, ml30: number, ml60: number, btl: number];

const spirits = (category: string, rows: Spirit[]): MenuRow[] =>
  rows.map(([name, ml30, ml60, btl]) => ({ name, category, ml30, ml60, btlRate: btl, tax: 'VAT 20%' as const }));
const priced = (category: string, tax: MenuRow['tax'], rows: [string, number | string | undefined, MenuRow['foodType']?][]): MenuRow[] =>
  rows.map(([name, rate, foodType]) => ({ name, category, rate, foodType, tax }));

const WHISKY = spirits('Whisky', [
  ['House Whisky', 190, 360, 5000], // update
  ['Single Malt 12Y', 300, 580, 7200], // update
  ['Royal Stag', 150, 280, 2600],
  ['Blenders Pride', 190, 360, 3400],
  ['Antiquity Blue', 220, 420, 3900],
  ['Teachers 50', 170, 320, 3000],
  ['100 Pipers', 180, 340, 3200],
  ['Black Dog', 200, 380, 3600],
  ['Johnnie Walker Red Label', 240, 460, 4400],
  ['Johnnie Walker Black Label', 380, 740, 7800],
  ['Chivas Regal 12Y', 400, 780, 8200],
  ['Jameson', 330, 640, 6400],
  ['Jack Daniels', 360, 700, 7000],
  ['Glenfiddich 12Y', 520, 1000, 10500],
  ['Talisker 10Y', 600, 1160, 12500],
  ['Amrut Fusion', 450, 880, 9000],
  ['Paul John Brilliance', 420, 820, 8600],
  ['Monkey Shoulder', 410, 800, 8400],
]);
const VODKA = spirits('Vodka', [
  ['Absolut', 250, 480, 4800],
  ['Smirnoff', 200, 380, 3200],
  ['Magic Moments', 170, 320, 2400],
  ['Romanov', 150, 280, 2000],
  ['Grey Goose', 450, 880, 9200],
  ['Belvedere', 480, 940, 9800],
  ['Ketel One', 320, 620, 6200],
  ['Ciroc', 400, 780, 8000],
  ['Stolichnaya', 260, 500, 5000],
  ['Svedka', 210, 400, 3800],
]);
const RUM = spirits('Rum', [
  ['Old Monk', 120, 220, 1700],
  ['Bacardi White', 160, 300, 2600],
  ['Bacardi Black', 170, 320, 2800],
  ['Captain Morgan', 180, 340, 3000],
  ['Havana Club 7Y', 300, 580, 6200],
  ['Kraken Black Spiced', 330, 640, 6800],
  ['Malibu', 190, 360, 3400],
  ['Contessa', 110, 200, 1500],
  ['McDowells No.1 Celebration', 130, 240, 1800],
  ['Don Papa', 360, 700, 7400],
]);
const GIN = spirits('Gin', [
  ['Bombay Sapphire', 260, 500, 5200],
  ['Tanqueray', 280, 540, 5600],
  ['Gordons', 200, 380, 3600],
  ['Hendricks', 420, 820, 8800],
  ['Greater Than', 240, 460, 4600],
  ['Jaisalmer', 330, 640, 6600],
  ['Stranger & Sons', 310, 600, 6200],
  ['Beefeater', 220, 420, 4000],
]);
const TEQUILA_BRANDY = spirits('Tequila & Brandy', [
  ['Jose Cuervo Gold', 260, 500, 5000],
  ['Patron Silver', 480, 940, 9800],
  ['Sauza Blanco', 230, 440, 4200],
  ['Olmeca Gold', 250, 480, 4600],
  ['Hennessy VS', 450, 880, 9200],
  ['Remy Martin VSOP', 520, 1000, 10800],
  ['Courvoisier VS', 430, 840, 8800],
  ['Honey Bee', 100, 180, 1300],
]);

const BEER = priced('Beer', 'VAT 20%', [
  ['Premium Lager 650 ml', 320], // update
  ['Kingfisher Strong 650 ml', 280],
  ['Kingfisher Ultra 650 ml', 340],
  ['Heineken 650 ml', 380],
  ['Corona 330 ml', 420],
  ['Budweiser Magnum 650 ml', 330],
  ['Tuborg Strong 650 ml', 270],
  ['Hoegaarden Wheat 330 ml', 460],
  ['Bira 91 White 330 ml', 300],
  ['Bira 91 Blonde 330 ml', 290],
  ['Simba Wit 330 ml', 310],
  ['Draught Pint', 220],
  ['Draught Pitcher', 780],
  ['Draught Tower 3 L', 1900],
]);
const COCKTAILS = priced('Cocktails', 'VAT 20%', [
  ['Classic Mojito', 380], // update
  ['Old Fashioned', 450], // update
  ['Espresso Martini', 480],
  ['Margarita', 420],
  ['Cosmopolitan', 430],
  ['Negroni', 460],
  ['Whisky Sour', 410],
  ['Long Island Iced Tea', 520],
  ['Moscow Mule', 400],
  ['Dark and Stormy', 410],
  ['Aperol Spritz', 470],
  ['Tom Collins', 390],
  ['Pina Colada', 440],
  ['Mai Tai', 470],
  ['Daiquiri', 400],
  ['Manhattan', 490],
  ['Paloma', 420],
  ['Bloody Mary', 430],
  ['Gin Basil Smash', 450],
]);
const MOCKTAILS = priced('Mocktails', 'GST 5%', [
  ['Virgin Mojito', 240], // update
  ['Cola', 130], // update
  ['Fresh Lime Soda', 120],
  ['Blue Lagoon', 220],
  ['Shirley Temple', 210],
  ['Cucumber Cooler', 200],
  ['Watermelon Mint Cooler', 220],
  ['Virgin Colada', 240],
  ['Iced Tea Peach', 190],
  ['Masala Soda', 110],
  ['Tender Coconut', 150],
  ['Cold Coffee', 200],
]);
const WINE = priced('Wine', 'VAT 20%', [
  ['House Red Wine', 370], // update
  ['House White Wine', 350],
  ['Sula Dindori Reserve Shiraz', 480],
  ['Sula Chenin Blanc', 420],
  ['Grover Zampa La Reserve', 520],
  ['Fratelli Sette', 560],
  ['KRSMA Sangiovese', 590],
  ['York Arros', 450],
  ['Jacobs Creek Chardonnay', 540],
  ['Yellow Tail Shiraz', 510],
  ['Prosecco Glass', 620],
  ['Rose Glass', 430],
]);
const STARTERS_VEG = priced('Starters Veg', 'GST 5%', [
  ['Paneer Tikka Achari', 320, 'Veg'],
  ['Hara Bhara Kebab', 280, 'Veg'],
  ['Crispy Corn', 240, 'Veg'],
  ['Veg Spring Rolls', 230, 'Veg'],
  ['Mushroom Pepper Fry', 290, 'Veg'],
  ['Gobi Manchurian Dry', 250, 'Veg'],
  ['Cheese Balls', 270, 'Veg'],
  ['French Fries', 180, 'Veg'],
  ['Salted Peanuts', 130, 'Veg'],
  ['Nachos with Salsa', 260, 'Veg'],
  ['Baby Corn Chilli', 260, 'Veg'],
  ['Veg Seekh Kebab', 300, 'Veg'],
  ['Dahi Ke Kebab', 310, 'Veg'],
  ['Paneer 65', 300, 'Veg'],
]);
const STARTERS_NONVEG = priced('Starters Non-Veg', 'GST 5%', [
  ['Peri Peri Chicken Wings', 370, 'Non-Veg'],
  ['Chicken 65', 310, 'Non-Veg'],
  ['Chicken Tikka', 340, 'Non-Veg'],
  ['Tandoori Chicken Half', 360, 'Non-Veg'],
  ['Fish Fingers', 380, 'Non-Veg'],
  ['Prawn Koliwada', 440, 'Non-Veg'],
  ['Mutton Seekh Kebab', 420, 'Non-Veg'],
  ['Chicken Lollipop', 330, 'Non-Veg'],
  ['Pepper Chicken Dry', 320, 'Non-Veg'],
  ['Apollo Fish', 390, 'Non-Veg'],
  ['Egg Bhurji Pav', 190, 'Egg'],
  ['Chilli Chicken Dry', 330, 'Non-Veg'],
  ['Malai Chicken Tikka', 350, 'Non-Veg'],
  ['Crispy Calamari', 430, 'Non-Veg'],
]);
const MAINS = priced('Mains', 'GST 5%', [
  ['Chicken Biryani', 400, 'Non-Veg'], // update
  ['Paneer Butter Masala', 360, 'Veg'], // update
  ['Butter Chicken', 420, 'Non-Veg'],
  ['Mutton Rogan Josh', 520, 'Non-Veg'],
  ['Dal Makhani', 280, 'Veg'],
  ['Palak Paneer', 330, 'Veg'],
  ['Kadai Chicken', 400, 'Non-Veg'],
  ['Fish Curry', 450, 'Non-Veg'],
  ['Prawn Masala', 520, 'Non-Veg'],
  ['Veg Biryani', 320, 'Veg'],
  ['Mutton Biryani', 520, 'Non-Veg'],
  ['Egg Curry', 260, 'Egg'],
  ['Mushroom Masala', 320, 'Veg'],
  ['Chicken Chettinad', 410, 'Non-Veg'],
  ['Veg Kolhapuri', 310, 'Veg'],
  ['Paneer Lababdar', 350, 'Veg'],
  ['Dal Tadka', 240, 'Veg'],
  ['Jeera Rice Bowl', 190, 'Veg'],
  ['Grilled Chicken Steak', 480, 'Non-Veg'],
  ['Spaghetti Arrabbiata', 360, 'Veg'],
  ['Chef Special Platter', undefined, 'Non-Veg'], // issue: no price
  ['Seasonal Veg Curry', undefined, 'Veg'], // issue: no price
]);
const BREADS_RICE = priced('Breads & Rice', 'GST 5%', [
  ['Butter Naan', 70, 'Veg'],
  ['Garlic Naan', 85, 'Veg'],
  ['Tandoori Roti', 40, 'Veg'],
  ['Laccha Paratha', 75, 'Veg'],
  ['Kulcha', 80, 'Veg'],
  ['Steamed Rice', 140, 'Veg'],
  ['Jeera Rice', 170, 'Veg'],
  ['Curd Rice', 160, 'Veg'],
  ['Lemon Rice', 160, 'Veg'],
  ['Veg Pulao', 220, 'Veg'],
  ['Malabar Paratha', 60, 'Veg'],
  ['Phulka', 35, 'Veg'],
]);
const DESSERTS = priced('Desserts', 'GST 5%', [
  ['Fudge Brownie', 240, 'Egg'],
  ['Gulab Jamun', 120, 'Veg'],
  ['Rasmalai', 150, 'Veg'],
  ['Vanilla Ice Cream', 130, 'Veg'],
  ['Sizzling Brownie', 290, 'Egg'],
  ['Tiramisu', 320, 'Egg'],
  ['New York Cheesecake', 340, 'Egg'],
  ['Kulfi Falooda', 180, 'Veg'],
  ['Fruit Salad with Ice Cream', 200, 'Veg'],
  ['Apple Pie', 260, 'Veg'],
  ['Mango Panna Cotta', 280, 'Veg'],
  ['Seasonal Dessert Special', 'N/A', 'Veg'], // issue: not a number
]);

// A duplicate of an earlier new row ("Espresso Martini"): the second occurrence needs input.
const DUPLICATE: MenuRow = { name: 'Espresso Martini', category: 'Cocktails', rate: 480, tax: 'VAT 20%' };

/** Every row in sheet order; the duplicate sits at the end of the cocktails. */
function buildRows(): MenuRow[] {
  return [
    ...WHISKY, ...VODKA, ...RUM, ...GIN, ...TEQUILA_BRANDY, ...BEER, ...COCKTAILS, DUPLICATE, ...MOCKTAILS, ...WINE,
    ...STARTERS_VEG, ...STARTERS_NONVEG, ...MAINS, ...BREADS_RICE, ...DESSERTS,
  ];
}

export const MENU_ROWS: readonly MenuRow[] = buildRows();

/** 1-based sheet rows (header = row 1) of the four rows with issues. */
export const ISSUE_ROWS: readonly number[] = MENU_ROWS.flatMap((r, i) => {
  const missing = (v: unknown) => v === undefined || v === '';
  const noPrice = missing(r.rate) && missing(r.btlRate) && missing(r.ml30) && missing(r.ml60);
  const notNumber = typeof r.rate === 'string' && Number.isNaN(Number(r.rate));
  const dup = r === DUPLICATE;
  return noPrice || notNumber || dup ? [i + 2] : [];
});

/** The workbook "menu-2026.xlsx", one sheet "Menu", built in memory. */
export async function buildMenuWorkbook(): Promise<Buffer> {
  const workbook = new ExcelJS.Workbook();
  const sheet = workbook.addWorksheet(SHEET_NAME);
  sheet.addRow([...HEADERS]);
  for (const r of MENU_ROWS) {
    sheet.addRow([r.name, r.category, r.rate ?? null, r.btlRate ?? null, r.ml30 ?? null, r.ml60 ?? null, r.foodType ?? null, r.tax]);
  }
  return Buffer.from(await workbook.xlsx.writeBuffer());
}
