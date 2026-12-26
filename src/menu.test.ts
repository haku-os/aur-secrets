import assert from "node:assert/strict"
import test from "node:test"
import { createSecretsMenuApp } from "./menu.ts"

test("el menú lista unlock lock test rotate", () => {
  process.env.AUR_SECRETS_TEST = "1"
  const app = createSecretsMenuApp()
  const view = app.view({ width: 40, height: 12, theme: { muted: 8 } })
  assert.match(view.text, /unlock/)
  assert.match(view.text, /lock/)
  assert.match(view.text, /test/)
  assert.match(view.text, /rotate/)
})
