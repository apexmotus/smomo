/**
 * Gauteng place names for the address form: suburbs, townships, sections and extensions,
 * each with the town it belongs to and the metro or district.
 *
 * Picking a suburb fills the form's City field with `town` and its province with Gauteng.
 * `town` is the name people use for where they live (Sandton, Soweto, Centurion, Benoni), not
 * the municipality, because that is what they type and what pros type for their base.
 *
 * Names only, no coordinates. The address form sends no point (migration 16), and a
 * suburb-centre point would make every "x km away" a guess.
 *
 * Sources: the East Rand area directory supplied for the smomo-test research site (8 December
 * 2026), and general knowledge for the rest of the province. Not surveyed: check any name that
 * matters before using it for more than suggestions.
 */
export type GautengMetro = 'Johannesburg' | 'Tshwane' | 'Ekurhuleni' | 'West Rand' | 'Sedibeng';

export type GautengPlace = {
  name: string;
  /** What goes in the City field. */
  town: string;
  metro: GautengMetro;
  /** Other spellings people type. */
  aka?: string[];
};

const range = (a: number, b: number) => Array.from({ length: b - a + 1 }, (_, i) => a + i);
const exts = (name: string, ...nums: (number | [number, number])[]) =>
  nums.flatMap((n) => (Array.isArray(n) ? range(n[0], n[1]) : [n])).map((n) => `${name} Ext ${n}`);

/** One town and the places in it. `towns` moves a name into a township that is its own town. */
type Group = { town: string; metro: GautengMetro; names: string[]; towns?: Record<string, string> };

const GROUPS: Group[] = [
  /* ───────────── City of Johannesburg ───────────── */
  {
    town: 'Johannesburg',
    metro: 'Johannesburg',
    names: [
      'Johannesburg CBD', 'Braamfontein', 'Marshalltown', 'Newtown', 'Doornfontein', 'Hillbrow', 'Berea', 'Yeoville', 'Bellevue', 'Bertrams', 'Jeppestown', 'Maboneng', 'Fordsburg', 'Mayfair', 'Vrededorp', 'Joubert Park',
      'Rosebank', 'Parktown', 'Parktown North', 'Parkview', 'Parkhurst', 'Parkwood', 'Saxonwold', 'Houghton Estate', 'Killarney', 'Melrose', 'Melrose North', 'Illovo', 'Craighall', 'Craighall Park', 'Dunkeld', 'Hyde Park', 'Westcliff', 'Forest Town', 'Emmarentia', 'Greenside', 'Linden', 'Victory Park', 'Northcliff', 'Melville', 'Westdene', 'Auckland Park', 'Richmond', 'Brixton', 'Crosby', 'Mayfair West',
      'Observatory', 'Kensington', 'Bezuidenhout Valley', 'Malvern', 'Cyrildene', 'Orange Grove', 'Norwood', 'Highlands North', 'Sydenham', 'Glenhazel', 'Linksfield', 'Savoy Estate', 'Waverley', 'Bramley', 'Lyndhurst', 'Sandringham', 'Oaklands', 'Orchards', 'Birnam',
      'Turffontein', 'Rosettenville', 'La Rochelle', 'Kenilworth', 'Booysens', 'Ormonde', 'Robertsham', 'Mondeor', 'Glenvista', 'Bassonia', 'Meredale', 'Winchester Hills', 'Glenanda', 'Oakdene', 'Alan Manor', 'Southgate', 'Ridgeway', 'Naturena', 'Elandspark', 'Regents Park', 'Haddon', 'Southdale', 'Forest Hill',
    ],
  },
  {
    town: 'Sandton',
    metro: 'Johannesburg',
    names: ['Sandton', 'Sandown', 'Sandhurst', 'Morningside', 'Morningside Manor', 'Rivonia', 'Bryanston', 'Hurlingham', 'Benmore Gardens', 'Parkmore', 'Wendywood', 'Strathavon', 'Atholl', 'Inanda', 'Woodmead', 'Sunninghill', 'Paulshof', 'Lonehill', 'Fourways', 'Dainfern', 'Kyalami', 'Douglasdale', 'Magaliessig', 'Witkoppen', 'Gallo Manor', 'Marlboro', 'Kelvin', 'Buccleuch', 'Edenburg'],
  },
  {
    town: 'Alexandra',
    metro: 'Johannesburg',
    names: ['Alexandra', 'East Bank'],
  },
  {
    town: 'Randburg',
    metro: 'Johannesburg',
    names: ['Randburg', 'Ferndale', 'Blairgowrie', 'Bordeaux', 'Robindale', 'Fontainebleau', 'Windsor', 'Cresta', 'Darrenwood', 'Randpark', 'Randpark Ridge', 'Bromhof', 'Olivedale', 'Northriding', 'Sharonlea', 'Jukskei Park', 'Boskruin', 'Bellairspark', 'Strijdompark', 'Honeydew', 'Zandspruit', 'Cosmo City'],
  },
  {
    town: 'Roodepoort',
    metro: 'Johannesburg',
    names: ['Roodepoort', 'Florida', 'Florida Park', 'Florida Hills', 'Maraisburg', 'Discovery', 'Constantia Kloof', 'Weltevredenpark', 'Wilro Park', 'Helderkruin', 'Little Falls', 'Ruimsig', 'Wilgeheuwel', 'Strubensvallei', 'Radiokop', 'Groblerpark', 'Horison', 'Lindhaven', 'Roodekrans', 'Witpoortjie', 'Davidsonville', 'Princess'],
  },
  {
    town: 'Soweto',
    metro: 'Johannesburg',
    names: ['Soweto', 'Orlando East', 'Orlando West', 'Diepkloof', 'Meadowlands', 'Dobsonville', 'Pimville', 'Kliptown', 'Dlamini', 'Chiawelo', 'Protea Glen', 'Protea North', 'Protea South', 'Naledi', 'Mapetla', 'Moletsane', 'Jabavu', 'Jabulani', 'Zola', 'Emdeni', 'Tladi', 'Senaoane', 'Phiri', 'Mofolo', 'Molapo', 'Moroka', 'Zondi', 'Klipspruit', 'Dube', 'Braamfischerville', 'Doornkop', 'Power Park', 'Noordgesig', 'Snake Park', 'Lufhereng'],
  },
  {
    town: 'Lenasia',
    metro: 'Johannesburg',
    names: ['Lenasia', 'Lenasia South', 'Ennerdale', 'Eldorado Park', 'Finetown', 'Lawley', 'Thembelihle', 'Orange Farm', 'Stretford', 'Drieziek'],
    towns: { 'Orange Farm': 'Orange Farm', Stretford: 'Orange Farm', Drieziek: 'Orange Farm', Ennerdale: 'Ennerdale', Finetown: 'Ennerdale', 'Eldorado Park': 'Eldorado Park' },
  },
  {
    town: 'Midrand',
    metro: 'Johannesburg',
    names: ['Midrand', 'Halfway House', 'Halfway Gardens', 'Vorna Valley', 'Noordwyk', 'Carlswald', 'Kyalami Hills', 'Blue Hills', 'Waterfall', 'Glen Austin', 'Crowthorne', 'President Park', 'Erand Gardens', 'Grand Central', 'Ivory Park', 'Rabie Ridge', 'Ebony Park', 'Kaalfontein'],
    towns: { 'Ivory Park': 'Ivory Park', 'Ebony Park': 'Ivory Park', 'Rabie Ridge': 'Ivory Park', Kaalfontein: 'Ivory Park' },
  },
  { town: 'Diepsloot', metro: 'Johannesburg', names: ['Diepsloot', ...exts('Diepsloot', [1, 12])] },

  /* ───────────── City of Tshwane ───────────── */
  {
    town: 'Pretoria',
    metro: 'Tshwane',
    names: [
      'Pretoria CBD', 'Arcadia', 'Sunnyside', 'Hatfield', 'Hillcrest', 'Brooklyn', 'Waterkloof', 'Waterkloof Ridge', 'Groenkloof', 'Muckleneuk', 'Lynnwood', 'Lynnwood Ridge', 'Lynnwood Glen', 'Lynnwood Manor', 'Menlo Park', 'Ashlea Gardens', 'Monument Park', 'Erasmuskloof', 'Garsfontein', 'Faerie Glen', 'Moreleta Park', 'Elarduspark', 'Wingate Park', 'Constantia Park', 'Woodhill', 'Silver Lakes', 'Equestria', 'Die Wilgers', 'Murrayfield', 'Silverton', 'Meyerspark', 'Queenswood', 'Kilner Park', 'Villieria', 'Rietfontein', 'Gezina', 'Capital Park', 'Mayville', 'Wonderboom', 'Wonderboom South', 'Pretoria North', 'Annlin', 'Sinoville', 'Montana', 'Montana Park', 'Doornpoort', 'Magalieskruin', 'Dorandia', 'Theresapark', 'Amandasig', 'Karenpark', 'Hermanstad', 'Pretoria West', 'Danville', 'Elandspoort', 'Proclamation Hill', 'Pretoria Gardens', 'Rosslyn', 'Akasia', 'Laudium', 'Erasmia', 'Eersterust', 'Lotus Gardens',
    ],
  },
  {
    town: 'Centurion',
    metro: 'Tshwane',
    names: ['Centurion', 'Lyttelton', 'Lyttelton Manor', 'Eldoraigne', 'Wierdapark', 'Zwartkop', 'Rooihuiskraal', 'Highveld', 'Irene', 'Doringkloof', 'Clubview', 'Valhalla', 'Hennopspark', 'Die Hoewes', 'Pierre van Ryneveld', 'Kosmosdal', 'Thatchfield', 'Midstream Estate', 'Heuweloord', 'Raslouw', 'Monavoni', 'Olievenhoutbosch'],
    towns: { Olievenhoutbosch: 'Olievenhoutbosch' },
  },
  {
    town: 'Mamelodi',
    metro: 'Tshwane',
    names: ['Mamelodi', 'Mamelodi East', 'Mamelodi West', 'Nellmapius', 'Stanza Bopape', 'Lusaka'],
  },
  { town: 'Atteridgeville', metro: 'Tshwane', names: ['Atteridgeville', 'Saulsville'] },
  {
    town: 'Soshanguve',
    metro: 'Tshwane',
    names: ['Soshanguve', 'Soshanguve South', 'Mabopane', 'Ga-Rankuwa', 'Winterveldt'],
    towns: { Mabopane: 'Mabopane', 'Ga-Rankuwa': 'Ga-Rankuwa', Winterveldt: 'Winterveldt' },
  },
  { town: 'Hammanskraal', metro: 'Tshwane', names: ['Hammanskraal', 'Temba', 'Majaneng', 'Kekana Gardens'] },
  { town: 'Bronkhorstspruit', metro: 'Tshwane', names: ['Bronkhorstspruit', 'Zithobeni', 'Ekangala', 'Rethabiseng'] },
  { town: 'Cullinan', metro: 'Tshwane', names: ['Cullinan', 'Refilwe', 'Rayton'] },

  /* ───────────── City of Ekurhuleni (the East Rand) ───────────── */
  {
    town: 'Kempton Park',
    metro: 'Ekurhuleni',
    names: [
      'Kempton Park', 'Allen Grove', 'Aston Manor', 'Birch Acres', 'Birchleigh', 'Birchleigh North', 'Bonaero Park', 'Bredell', 'Chloorkop', 'Cresslawn', 'Croydon', 'Edleen', 'Esther Park', 'Glen Marais', 'Isando', 'Kempton Park Central', 'Kempton Park West', 'Nimrod Park', 'Norkem Park', 'Pomona', 'Rhodesfield', 'Spartan', 'Terenure', 'Van Riebeeck Park',
      'Kempton Park CBD', ...exts('Kempton Park', [1, 5]), ...exts('Birch Acres', 3, 6, 26), ...exts('Glen Marais', 1, 24, 25, 26), 'Glen Marais AH', ...exts('Norkem Park', [1, 3]), 'Pomona AH', 'Bredell AH', ...exts('Rhodesfield', 1), ...exts('Van Riebeeck Park', 5), ...exts('Terenure', 3, 7),
    ],
  },
  {
    town: 'Alberton',
    metro: 'Ekurhuleni',
    names: ['Alberton', 'Alberante', 'Albertsdal', 'Alrode', 'Alrode South', 'Bassonia Rock', 'Brackendowns', 'Brackenhurst', 'Eden Park', 'Florentia', 'General Albertspark', 'Mayberry Park', 'Meyersdal', 'New Redruth', 'Newmarket Park', 'Raceview', 'Randhart', 'South Crest', 'Verwoerdpark', 'Meyersdal Nature Estate'],
  },
  {
    town: 'Benoni',
    metro: 'Ekurhuleni',
    names: [
      'Benoni', 'Actonville', 'Airfield', 'Alphen Park', 'Brentwood Park', 'Crystal Park', 'Farrarmere', 'Goedeburg', 'Lakefield', 'Mackenzie Park', 'Mayfield', 'Morehill', 'New Modder', 'Northmead', 'Northvilla', 'Petit', 'Rynfield', 'Rynsoord', 'The Stewards', 'Wattville', 'Western Extension',
      ...exts('Actonville', 4), ...exts('Crystal Park', 1, 2, 3, 18), ...exts('Mayfield', 1), 'Rynfield AH', 'Brentwood Park AH',
    ],
  },
  {
    town: 'Daveyton',
    metro: 'Ekurhuleni',
    names: ['Daveyton', 'Chris Hani', 'Chief A Luthuli Park', 'Lindelani Village', ...exts('Daveyton', 1, 2, 3, 4, 6, 7, 12)],
  },
  {
    town: 'Etwatwa',
    metro: 'Ekurhuleni',
    names: ['Etwatwa', 'Steve Biko', 'Magoba Village', 'Umgababa', ...exts('Etwatwa', [1, 4], [7, 15], 18, 19, 21, 24, [30, 36])],
  },
  {
    town: 'Boksburg',
    metro: 'Ekurhuleni',
    names: [
      'Boksburg', 'Atlasville', 'Bardene', 'Bartlett', 'Berton Park', 'Beyers Park', 'Boksburg North', 'Boksburg South', 'Boksburg West', 'Cinderella', 'Comet', 'Dawn Park', 'Dayanglen', 'Delmore Park', 'Freeway Park', 'Impala Park', 'Jansen Park', 'Libradene', 'Parkdene', 'Parkhaven', 'Parkrand', 'Ravenswood', 'Reiger Park', 'Sunward Park', 'Van Dyk Park', 'Witfield',
      ...exts('Delmore Park', 2), ...exts('Parkhaven', 3), ...exts('Reiger Park', 9),
    ],
  },
  {
    town: 'Brakpan',
    metro: 'Ekurhuleni',
    names: ['Brakpan', 'Anzac', 'Brakpan CBD', 'Brenthurst', 'Dalpark', 'Dalview', 'Helderwyk', 'Huntingdon', 'Kenleaf', 'Leachville', 'Minnebron', 'Sallies Village', 'Sherwood Gardens', 'Sonneveld', 'Sunair Park', 'Vulcania', 'Vulcania South'],
  },
  {
    town: 'Tsakane',
    metro: 'Ekurhuleni',
    names: ['Tsakane', 'Geluksdal', ...exts('Geluksdal', [1, 3]), ...exts('Tsakane', 1, 5, 8, 9, [11, 13], [15, 17], 19)],
  },
  {
    town: 'Edenvale',
    metro: 'Ekurhuleni',
    names: ['Edenvale', 'Dowerglen', 'Dunvegan', 'Eastleigh', 'Edenglen', 'Edenvale Central', 'Hurlyvale', 'Illiondale', 'Isandovale', 'Sebenza', 'Greenstone Hill'],
  },
  {
    town: 'Bedfordview',
    metro: 'Ekurhuleni',
    names: ['Bedfordview', 'Bedford Gardens', 'Bedford Park', 'Essexwold', 'Morninghill', 'Oriel'],
  },
  {
    town: 'Germiston',
    metro: 'Ekurhuleni',
    names: [
      'Germiston', 'Albemarle', 'Buhle Park', 'Castleview', 'Cruywagen Park', 'Dawnview', 'Delville', 'Denlee', 'Dinwiddie', 'Elandsfontein Rail', 'Elandshaven', 'Elsburg', 'Elspark', 'Estera', 'Fishers’ Hill', 'Georgetown', 'Gerdview', 'Hazel Park', 'Homestead', 'Klopperpark', 'Lambton', 'Lambton Gardens', 'Marlands', 'Mimosa Park', 'Parkhill Gardens', 'Primrose', 'Primrose Hill', 'Rondebult', 'Wadeville', 'Witkoppie',
      ...exts('Germiston', 3),
    ],
  },
  {
    town: 'Springs',
    metro: 'Ekurhuleni',
    names: ['Springs', 'Bakerton', 'Casseldale', 'Daggafontein', 'Dal Fouche', 'Dersley', 'East Geduld', 'Edelweiss', 'Geduld', 'Modder East', 'Paul Krugersoord', 'Payneville', 'Petersfield', 'Pollak Park', 'Presidentsdam', 'Reedville', 'Rowhill', 'Selcourt', 'Selection Park', 'Sharon Park', 'Struisbult', 'Strubenvale', 'Welgedacht', 'Wright Park'],
  },
  {
    town: 'Kwa-Thema',
    metro: 'Ekurhuleni',
    names: ['Kwa-Thema', 'Kwa-Thema Phase 1', 'Kwa-Thema Phase 2', 'Kwa-Thema Phase 3', ...exts('Kwa-Thema', 6, 7), 'Masimini', 'White City', 'Mthembu Village', 'Thembilisha', 'Langaville', ...exts('Langaville', [1, 6], 8, 9)],
  },
  {
    town: 'Nigel',
    metro: 'Ekurhuleni',
    names: ['Nigel', 'Alra Park', 'Dunnottar', 'Ferryvale', 'Jameson Park', 'Mackenzieville', 'Marievale', 'Noycedale', 'Pretoriusstad', 'Prosperita', 'Sharondale', 'Sub-Nigel', 'Visagie Park', ...exts('Alra Park', 1)],
  },
  { town: 'Duduza', metro: 'Ekurhuleni', names: ['Duduza', 'Bluegum View', 'Masetjhaba View'] },
  {
    town: 'Thembisa',
    metro: 'Ekurhuleni',
    names: ['Thembisa', 'Ecaleni', 'Ehlanzeni', 'Emangweni', 'Emfihlweni', 'Endulweni', 'Entshonalanga', 'Hospital View', 'Igqagqa', 'Ililiba', 'Inxiweni', 'Kopanong', 'Leboeng', 'Lifateng', 'Makulong', 'Maokeng', 'Mashimong', 'Moriting', 'Phomolong', 'Sedibeng', 'Sethokga', 'Tlamatlama', 'Umthambeka', 'Vusimuzi', 'Winnie Mandela', ...exts('Thembisa', 7, 26)],
  },
  {
    town: 'Katlehong',
    metro: 'Ekurhuleni',
    names: ['Katlehong', 'AP Khumalo', 'Goba', 'Hlahane', 'Hlahatsi', 'Katlehong South', 'Kwenele', 'Likole', 'Magagula Heights', 'Mavimbela', 'Mokoena', 'Moleleki', 'Monise', 'Moseleke', 'Moseleke East', 'Ncala', 'Nhlapo', 'Palm Ridge', 'Ramakonopi', 'Ramakonopi East', 'Sakhile', 'Siluma View', 'Spruitview', 'Tshongweni', 'Twala', 'Zonkizizwe', ...exts('Palm Ridge', 4, 7, 8, [24, 26], 28, 30, 32), 'Zonkizizwe Zone 1'],
  },
  {
    town: 'Thokoza',
    metro: 'Ekurhuleni',
    names: ['Thokoza', 'Thokoza Gardens', 'Othandweni', 'Khumula Baji Section', 'Phola Park', 'Thokoza Ext 1 (Everest)', ...exts('Thokoza', 2, 3), ...exts('Phola Park', 1, 2)],
  },
  {
    town: 'Vosloorus',
    metro: 'Ekurhuleni',
    names: ['Vosloorus', 'Mabuya Park', 'Marimba Gardens', 'Mfundo Park', 'Nguni Section', 'Sotho Section', ...exts('Marimba Gardens', 9), ...exts('Mfundo Park', 30), ...exts('Nguni Section', 9), ...exts('Vosloorus', 2, 3, [5, 8], 10, 14, 16, 20, 25, 31)],
  },

  /* ───────────── West Rand ───────────── */
  {
    town: 'Krugersdorp',
    metro: 'West Rand',
    names: ['Krugersdorp', 'Krugersdorp North', 'Krugersdorp West', 'Monument', 'Noordheuwel', 'Kenmare', 'Rant-en-Dal', 'Silverfields', 'Mindalore', 'Wentworth Park', 'Featherbrooke Estate', 'Chancliff', 'Lewisham', 'Munsieville', 'Kagiso', 'Azaadville', 'Rietvallei'],
    towns: { Kagiso: 'Kagiso', Azaadville: 'Kagiso', Rietvallei: 'Kagiso' },
  },
  { town: 'Muldersdrift', metro: 'West Rand', names: ['Muldersdrift', 'Lanseria'] },
  { town: 'Magaliesburg', metro: 'West Rand', names: ['Magaliesburg'] },
  {
    town: 'Randfontein',
    metro: 'West Rand',
    names: ['Randfontein', 'Greenhills', 'Helikon Park', 'Finsbury', 'Randgate', 'Aureus', 'Toekomsrus', 'Mohlakeng'],
  },
  { town: 'Westonaria', metro: 'West Rand', names: ['Westonaria', 'Bekkersdal', 'Glenharvie', 'Venterspost'] },
  { town: 'Carletonville', metro: 'West Rand', names: ['Carletonville', 'Khutsong', 'Oberholzer', 'Blybank', 'Fochville', 'Wedela', 'Kokosi'] },

  /* ───────────── Sedibeng ───────────── */
  {
    town: 'Vereeniging',
    metro: 'Sedibeng',
    names: ['Vereeniging', 'Three Rivers', 'Three Rivers East', 'Arcon Park', 'Duncanville', 'Peacehaven', 'Unitas Park', 'Waldrift', 'Bedworth Park', 'Steel Park', 'Falcon Ridge', 'Risiville', 'Sharpeville'],
  },
  { town: 'Vanderbijlpark', metro: 'Sedibeng', names: ['Vanderbijlpark', 'Sonland Park', 'Bophelong', 'Boipatong', 'Vaal Marina'] },
  { town: 'Sebokeng', metro: 'Sedibeng', names: ['Sebokeng', 'Evaton', 'Evaton West', 'Evaton North', 'Palm Springs', 'Lakeside'] },
  { town: 'Meyerton', metro: 'Sedibeng', names: ['Meyerton', 'Henley on Klip', 'Walkerville', 'De Deur', 'Kliprivier', 'Daleside'] },
  { town: 'Heidelberg', metro: 'Sedibeng', names: ['Heidelberg', 'Ratanda', 'Shalimar Ridge'] },
];

/** Other spellings people use. An extension inherits its suburb's ("Tembisa Ext 7"). */
const AKA: Record<string, string[]> = {
  Thembisa: ['Tembisa'],
  'Kwa-Thema': ['KwaThema'],
  Thokoza: ['Tokoza'],
  'Ga-Rankuwa': ['GaRankuwa', 'Garankuwa'],
  'Chief A Luthuli Park': ['Chief Albert Luthuli Park'],
  'Fishers’ Hill': ["Fisher's Hill", 'Fishers Hill'],
  Alexandra: ['Alex'],
  'Johannesburg CBD': ['Joburg CBD', 'Jozi CBD'],
  Winterveldt: ['Winterveld'],
  Braamfischerville: ['Bram Fischerville'],
};

function akaFor(name: string): string[] | undefined {
  if (AKA[name]) return AKA[name];
  const base = Object.keys(AKA).find((b) => name.startsWith(`${b} `));
  return base ? AKA[base].map((alt) => alt + name.slice(base.length)) : undefined;
}

export const GAUTENG_PLACES: GautengPlace[] = GROUPS.flatMap((g) =>
  g.names.map((name) => ({ name, town: g.towns?.[name] ?? g.town, metro: g.metro, aka: akaFor(name) })),
);

/** Lower case, letters and digits only, "extension" as "ext": how names are compared. */
export function placeKey(s: string): string {
  return s
    .toLowerCase()
    .replace(/extension/g, 'ext')
    .replace(/[^a-z0-9]/g, '');
}

const BY_KEY = new Map<string, GautengPlace>();
for (const p of GAUTENG_PLACES) for (const n of [p.name, ...(p.aka ?? [])]) if (!BY_KEY.has(placeKey(n))) BY_KEY.set(placeKey(n), p);

/** The place with this name or spelling, if it is on the list. */
export function findGautengPlace(name: string): GautengPlace | undefined {
  return BY_KEY.get(placeKey(name));
}

/** "Kempton Park, Ekurhuleni" for a suburb; "Ekurhuleni" for a town itself. */
export function gautengContext(p: GautengPlace): string {
  return p.name === p.town ? p.metro : `${p.town}, ${p.metro}`;
}
