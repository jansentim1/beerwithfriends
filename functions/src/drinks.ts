// The drinks a beer doc can name, mirrored from BeerKit's DrinkCatalog (the
// source of truth for order and copy) and pinned in firestore.rules. A BeerKit
// test compares the three lists, so a new drink is added in all of them or
// the gate goes red.
//
// `variant` is the exact drink; `drink` is the ten-value glass apps from
// before families still read. A push names the variant when it knows it.

export const DRINK_IDS = ["pils", "fluitje", "witbier", "blond", "tripel", "ipa", "stout", "special", "pint", "stein", "red", "white", "rose", "orange", "bubbles", "wine", "whisky", "rum", "gin", "jenever", "cognac", "cocktail", "spritz", "gintonic", "mojito", "margarita", "tequila", "sambuca", "vodka", "jagermeister", "salmari", "limoncello", "water", "cola", "babymilk"];

/** "Tim is having ${phrase}" */
export const drinkPhrase: Record<string, string> = {
  // beer
  pils: "a pils 🍺",
  fluitje: "a fluitje 🍺",
  witbier: "a witbier 🍺",
  blond: "a blond 🍺",
  tripel: "a tripel 🍺",
  ipa: "an IPA 🍺",
  stout: "a stout 🍺",
  special: "a special beer 🍺",
  pint: "a pint 🍺",
  stein: "a stein 🍺",
  // wine
  red: "a glass of red 🍷",
  white: "a glass of white 🍷",
  rose: "a glass of rosé 🍷",
  orange: "a glass of orange wine 🍷",
  bubbles: "bubbles 🍷",
  wine: "a glass of wine 🍷",
  // spirits
  whisky: "a whisky 🥃",
  rum: "a rum 🥃",
  gin: "a gin 🥃",
  jenever: "a jenever 🥃",
  cognac: "a cognac 🥃",
  // cocktails
  cocktail: "a cocktail 🍸",
  spritz: "an Aperol spritz 🍸",
  gintonic: "a gin tonic 🍸",
  mojito: "a mojito 🍸",
  margarita: "a margarita 🍸",
  // shots
  tequila: "a shot of tequila 🥂",
  sambuca: "a shot of sambuca 🥂",
  vodka: "a shot of vodka 🥂",
  jagermeister: "a Jägermeister 🥂",
  salmari: "a dropshot 🥂",
  limoncello: "a limoncello 🥂",
  // zero
  babymilk: "a bottle of baby milk 🍼",
  water: "a glass of water 🥤",
  cola: "a cola 🥤",
};

/** The exact drink when the doc names one we know, else the old glass, else pils. */
export function phraseFor(beer: { drink?: string; variant?: string }): string {
  return (beer.variant && drinkPhrase[beer.variant]) || drinkPhrase[beer.drink ?? "pils"] || drinkPhrase.pils;
}
