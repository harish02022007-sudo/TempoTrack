/** @type {import('tailwindcss').Config} */
export default {
  darkMode: 'class',
  content: ['./index.html', './src/**/*.{js,ts,jsx,tsx}'],
  theme: {
    extend: {
      colors: {
        navy: {
          deep: '#0B1220',
          surface: '#111C2E',
          border: '#1E2D45',
        },
        brand: {
          blue: '#2563EB',
          electric: '#3B82F6',
          cyan: '#06B6D4',
          teal: '#14B8A6',
        },
        surface: {
          light: '#F5F8FC',
          card: '#FFFFFF',
        },
        ink: {
          primary: '#172033',
          secondary: '#64748B',
        },
      },
      fontFamily: {
        sans: ['Inter', 'Noto Sans Tamil', 'system-ui', 'sans-serif'],
      },
      boxShadow: {
        soft: '0 4px 20px -2px rgba(11, 18, 32, 0.06), 0 1px 4px -1px rgba(11, 18, 32, 0.04)',
        glow: '0 8px 24px -4px rgba(37, 99, 235, 0.25)',
      },
    },
  },
  plugins: [],
};
