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
