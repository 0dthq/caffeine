/** @type {import('tailwindcss').Config} */
export default {
  content: ["./index.html", "./src/**/*.{ts,tsx}"],
  theme: {
    extend: {
      colors: {
        // Caffeine "Crema / Espresso" palette (mirrors ios/Design/tokens.json).
        // Accent: crema amber. 500 = dark-mode accent, 600 = solid-button amber.
        emerald: {
          50: "#FEF6EC",
          100: "#FCE8D0",
          200: "#FAD3A8",
          300: "#F8BC7C",
          400: "#F7AC60",
          500: "#F6A04A",
          600: "#C8742A",
          700: "#A05A20",
          800: "#7A4419",
          900: "#5A3213",
          950: "#321B09",
        },
        // Flow/info family -> coffee flow-teal (#5FB0C9 base), replaces blue.
        sky: {
          50: "#EEF8FB",
          100: "#D5EEF5",
          200: "#B0DEEC",
          300: "#8FD3E8",
          400: "#76C1D9",
          500: "#5FB0C9",
          600: "#3F8DA8",
          700: "#2F6E85",
          800: "#245566",
          900: "#193D4A",
          950: "#0F2630",
        },
        // Critical family -> muted brick (#9E4234 / #E0785F), replaces red/rose.
        red: {
          50: "#FBF0ED",
          100: "#F6DDD6",
          200: "#EEBDB0",
          300: "#E9A090",
          400: "#E0785F",
          500: "#C75A44",
          600: "#9E4234",
          700: "#823528",
          800: "#662B22",
          900: "#4D211B",
          950: "#2D130F",
        },
        rose: {
          50: "#FBF0ED",
          100: "#F6DDD6",
          200: "#EEBDB0",
          300: "#E9A090",
          400: "#E0785F",
          500: "#C75A44",
          600: "#9E4234",
          700: "#823528",
          800: "#662B22",
          900: "#4D211B",
          950: "#2D130F",
        },
        // Surfaces/text: warm greys. 950 page, 900 card, 800 border (dark).
        neutral: {
          50: "#FBF8F3",
          100: "#F6EFE4",
          200: "#E3D6C4",
          300: "#CCBBA5",
          400: "#A89683",
          500: "#8A7566",
          600: "#6E5A49",
          700: "#45382F",
          800: "#2A211C",
          900: "#19120F",
          950: "#100C0A",
        },
      },
    },
  },
  plugins: [],
};
