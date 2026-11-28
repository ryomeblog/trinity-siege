/** @type {import('tailwindcss').Config} */
export default {
  content: ["./index.html", "./src/renderer/**/*.{ts,tsx,js,jsx}"],
  theme: {
    extend: {
      colors: {
        ink: "#1a1a22",
        paper: "#f4efe6",
        paper2: "#e9e2d3",
        paper3: "#ddd1b8",
        accent: "#2e6da4",
        warn: "#c0392b",
        ok: "#3e8e3e",
      },
    },
  },
  plugins: [],
};
