// See the Tailwind configuration guide for advanced usage
// https://tailwindcss.com/docs/configuration

const plugin = require("tailwindcss/plugin")
const fs = require("fs")
const path = require("path")

const primary = "#1B4048"

module.exports = {
  content: [
    "./js/**/*.js",
    "../lib/*_web.ex",
    "../lib/*_web/**/*.*ex"
  ],
  // ponytail: safelist dynamic grid-cols (runtime interpolation evades Tailwind JIT scan)
  safelist: [
    {
      pattern: /grid-cols-(1|4|5)/,
      variants: ["md", "lg"],
    },
  ],
  theme: {
    extend: {
      colors: {
        primary: {DEFAULT: primary, hover: "#133239"},
        interactive: {DEFAULT: "#286875", hover: primary},
        selected: "#EAF2F3",
        surface: {DEFAULT: "#FFFFFF", muted: "#F8FAFC", hover: "#F1F5F9"},
        border: {DEFAULT: "#E2E8F0", strong: "#7D899B"},
        text: {DEFAULT: "#1F2937", secondary: "#475569", muted: "#5B6B81"},
        success: {DEFAULT: "#157A39", surface: "#F0FDF4"},
        warning: {DEFAULT: "#995A07", surface: "#FEFCE8"},
        danger: {DEFAULT: "#B91C1C", surface: "#FEF2F2"},
      },
      fontSize: {
        compact: ["0.8125rem", {lineHeight: "1.25rem"}],
      },
      minHeight: ({theme}) => ({
        "control-compact": theme("spacing.8"),
        control: theme("spacing.9"),
        "control-touch": theme("spacing.11"),
        "table-row": theme("spacing.12"),
      }),
    },
  },
  plugins: [
    require("@tailwindcss/forms"),
    // Allows prefixing tailwind classes with LiveView classes to add rules
    // only when LiveView classes are applied, for example:
    //
    //     <div class="phx-click-loading:animate-ping">
    //
    plugin(({addVariant}) => addVariant("phx-no-feedback", [".phx-no-feedback&", ".phx-no-feedback &"])),
    plugin(({addVariant}) => addVariant("phx-click-loading", [".phx-click-loading&", ".phx-click-loading &"])),
    plugin(({addVariant}) => addVariant("phx-submit-loading", [".phx-submit-loading&", ".phx-submit-loading &"])),
    plugin(({addVariant}) => addVariant("phx-change-loading", [".phx-change-loading&", ".phx-change-loading &"])),

    // Embeds Heroicons (https://heroicons.com) into your app.css bundle
    // See your `CoreComponents.icon/1` for more information.
    //
    plugin(function({matchComponents, theme}) {
      let iconsDir = path.join(__dirname, "./vendor/heroicons/optimized")
      let values = {}
      let icons = [
        ["", "/24/outline"],
        ["-solid", "/24/solid"],
        ["-mini", "/20/solid"]
      ]
      icons.forEach(([suffix, dir]) => {
        fs.readdirSync(path.join(iconsDir, dir)).map(file => {
          let name = path.basename(file, ".svg") + suffix
          values[name] = {name, fullPath: path.join(iconsDir, dir, file)}
        })
      })
      matchComponents({
        "hero": ({name, fullPath}) => {
          let content = fs.readFileSync(fullPath).toString().replace(/\r?\n|\r/g, "")
          return {
            [`--hero-${name}`]: `url('data:image/svg+xml;utf8,${content}')`,
            "-webkit-mask": `var(--hero-${name})`,
            "mask": `var(--hero-${name})`,
            "mask-repeat": "no-repeat",
            "background-color": "currentColor",
            "vertical-align": "middle",
            "display": "inline-block",
            "width": theme("spacing.5"),
            "height": theme("spacing.5")
          }
        }
      }, {values})
    })
  ]
}
