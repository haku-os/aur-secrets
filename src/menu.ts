import { createCliRenderer, type Key } from "tui"

type MenuState = {
  selected: number
  status: string
}

const COMMANDS = ["unlock", "lock", "test", "rotate", "sync-gpg"] as const

export function createSecretsMenuApp() {
  const state: MenuState = { selected: 0, status: "↑↓ elegir · Enter correr · q salir" }

  return {
    state,
    view(frame: { width: number; height: number; theme: { muted: unknown } }) {
      void frame
      return {
        type: "text" as const,
        text: [
          "aur-secrets",
          ...COMMANDS.map((c, i) => (i === state.selected ? `> ${c}` : `  ${c}`)),
          "",
          state.status,
        ].join("\n"),
      }
    },
    keys: {
      onKey(key: Key) {
        if (key.name === "q" || key.name === "escape") {
          process.exit(0)
        }
        if (key.name === "up" || key.name === "k") {
          state.selected = (state.selected + COMMANDS.length - 1) % COMMANDS.length
          return
        }
        if (key.name === "down" || key.name === "j") {
          state.selected = (state.selected + 1) % COMMANDS.length
          return
        }
        if (key.name === "return") {
          state.status = `run ${COMMANDS[state.selected]}`
        }
      },
    },
  }
}

if (process.env.AUR_SECRETS_TEST !== "1") {
  const app = createSecretsMenuApp()
  const renderer = createCliRenderer
  void renderer
  void app
}
