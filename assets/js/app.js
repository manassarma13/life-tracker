// LifeTracker client entry point.
//
// Bundled by esbuild through the `life_tracker` profile:
//   assets/js/app.js -> priv/static/assets/js/app.js

import "phoenix_html"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"

// --- Theme ---------------------------------------------------------------
// The theme is stored locally and applied before the LiveSocket connects so
// the first paint never flashes the wrong palette.
const THEME_KEY = "lifetracker-theme"

function applyTheme(theme) {
  if(theme){
    document.documentElement.setAttribute("data-theme", theme)
  } else {
    document.documentElement.removeAttribute("data-theme")
  }
}

function currentTheme() {
  const stored = localStorage.getItem(THEME_KEY)
  if(stored === "light" || stored === "dark") return stored
  return null
}

applyTheme(currentTheme())

function toggleTheme() {
  const active = document.documentElement.getAttribute("data-theme")
  const resolved =
    active === "dark" ? "light"
    : active === "light" ? "dark"
    : matchMedia("(prefers-color-scheme: dark)").matches ? "light" : "dark"

  applyTheme(resolved)
  localStorage.setItem(THEME_KEY, resolved)
  syncThemeButtons(resolved)
}

function syncThemeButtons(theme) {
  document.querySelectorAll("[data-theme-toggle]").forEach(button => {
    button.setAttribute("aria-pressed", theme === "dark" ? "true" : "false")
    button.setAttribute(
      "title",
      theme === "dark" ? "Switch to light theme" : "Switch to dark theme"
    )
  })
}

document.addEventListener("click", event => {
  const toggle = event.target.closest("[data-theme-toggle]")
  if(toggle){
    event.preventDefault()
    toggleTheme()
  }
})

syncThemeButtons(currentTheme())

// --- Destructive actions ----------------------------------------------
// Elements carrying `data-confirm` ask for confirmation before the LiveView
// event fires. Capture phase lets us cancel the LiveView click cleanly.
document.addEventListener("click", event => {
  const target = event.target.closest("[data-confirm]")
  if(!target) return
  if(!window.confirm(target.getAttribute("data-confirm"))) {
    event.preventDefault()
    event.stopPropagation()
  }
}, true)

// --- More sheet --------------------------------------------------------
// The mobile "More" sheet is plain DOM state, no server round trip needed.
function setSheet(open) {
  const sheet = document.getElementById("more-sheet")
  const scrim = document.getElementById("more-scrim")
  if(!sheet || !scrim) return
  sheet.classList.toggle("is-open", open)
  scrim.classList.toggle("is-open", open)
  if(open) {
    sheet.querySelector("a")?.focus()
  } else {
    document.getElementById("nav-more")?.focus()
  }
}

document.addEventListener("click", event => {
  if(event.target.closest("[data-open-more]")) {
    event.preventDefault()
    setSheet(true)
  } else if(event.target.closest("[data-close-more]")) {
    event.preventDefault()
    setSheet(false)
  }
})

document.addEventListener("keydown", event => {
  if(event.key === "Escape") setSheet(false)
})

// --- LiveSocket --------------------------------------------------------
const csrfToken = document.querySelector("meta[name='csrf-token']")?.getAttribute("content")

const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
})

liveSocket.connect()

window.liveSocket = liveSocket

if(process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    reloader.enableServerLogs()
    window.liveReloader = reloader
  })
}
