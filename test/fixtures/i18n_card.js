// i18n-card: renders a wrapped card with its texts in the user's profile language.
// Any string value "t:<key>" inside `card` is replaced by CATALOGUE[lang][key].
const I18N_CARD_VERSION = "1.0.0";
const FALLBACK = "en";

const CATALOGUE = {
  en: {
    up: "Up", down: "Down", ok: "OK",
    back: "Back", tv: "TV",
    volume_down: "Volume down", volume_up: "Volume up",
    power_on: "On", power_off: "Off",
    apple_tv_living_room: "Apple TV Living Room",
  },
  de: {
    up: "Hoch", down: "Runter", ok: "OK",
    back: "Zurück", tv: "TV",
    volume_down: "Leiser", volume_up: "Lauter",
    power_on: "Ein", power_off: "Aus",
    apple_tv_living_room: "Apple TV Wohnzimmer",
  },
  fr: {
    // comment inside: { not a brace }
    up: "Haut", back: "Retour",
    display: "Écran", quote: "Dit \"oui\"",
    confirm: 'Redémarrer le DMP-A6 ?',
  },
  "pt-BR": { up: "Cima" },
};

function translate(value, dict) {
  if (typeof value === "string") {
    if (!value.startsWith("t:")) return value;
    const key = value.slice(2);
    return dict[key] ?? CATALOGUE[FALLBACK][key] ?? key;
  }
  return value;
}

export { CATALOGUE, translate };
