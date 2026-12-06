// Per-device, so the phone can ring while the desktop stays quiet.
const KEY = "pupwatch:dog-alarm"
const VOLUME_KEY = "pupwatch:dog-alarm-volume"
// A square wave at 0.4 is already piercing, so the default 50% gives 0.2.
const MAX_GAIN = 0.4

// Shared across mounts: a LiveView reconnect remounts the hook, and a fresh context
// made outside a user gesture starts suspended, so it would stay silent.
let ctx

const audio = () => (ctx ||= new AudioContext())

export const DogAlarm = {
  mounted() {
    this.toggleBtn = this.el.querySelector("[data-toggle]")
    this.stopBtn = this.el.querySelector("[data-stop]")
    this.volumeBox = this.el.querySelector("[data-volume-box]")
    this.volumeInput = this.el.querySelector("[data-volume]")
    this.on = localStorage.getItem(KEY) === "on"
    this.volumeInput.value = localStorage.getItem(VOLUME_KEY) ?? 50

    this.listening = new AbortController()
    const opts = {signal: this.listening.signal}

    audio().addEventListener("statechange", () => this.render(), opts)

    // Browsers only let audio start from a user gesture, and suspend it again on their own
    // (screen off, backgrounded tab); any tap or a return to the page resumes it.
    this.unlock = () => this.on && audio().resume()
    document.addEventListener("pointerdown", this.unlock, opts)
    document.addEventListener("keydown", this.unlock, opts)
    document.addEventListener(
      "visibilitychange",
      () => document.visibilityState === "visible" && this.unlock(),
      opts,
    )

    // Read before the document listener resumes audio, so a tap on the muted button arms it
    // instead of switching the alarm off.
    this.toggleBtn.addEventListener(
      "pointerdown",
      () => (this.arming = this.on && ctx.state !== "running"),
      opts,
    )
    this.toggleBtn.addEventListener("click", () => {
      if (this.arming) return void (this.arming = false)
      this.on = !this.on
      localStorage.setItem(KEY, this.on ? "on" : "off")
      if (!this.on) this.stop()
      this.render()
    }, opts)
    this.stopBtn.addEventListener("click", () => this.stop(), opts)
    this.volumeInput.addEventListener("change", () => {
      localStorage.setItem(VOLUME_KEY, this.volumeInput.value)
      if (!this.timer) audio().resume().then(() => this.beep(880))
    }, opts)

    this.handleEvent("dog_arrived", () => this.on && this.ring())
    this.handleEvent("dog_left", () => this.stop())
    this.render()
  },

  destroyed() {
    this.stop()
    this.listening.abort()
  },

  beep(freq) {
    const ctx = audio()
    // A suspended context's clock is frozen: beeps scheduled now would all fire together,
    // stacked, the moment it resumes.
    if (ctx.state !== "running") return void ctx.resume()
    const t = ctx.currentTime
    const osc = ctx.createOscillator()
    const gain = ctx.createGain()
    osc.type = "square"
    osc.frequency.value = freq
    gain.gain.setValueAtTime((this.volumeInput.value / 100) * MAX_GAIN, t)
    gain.gain.setValueAtTime(0, t + 0.35)
    osc.connect(gain).connect(ctx.destination)
    osc.start(t)
    osc.stop(t + 0.36)
  },

  ring() {
    if (this.timer) return
    let high = true

    const tick = () => {
      this.beep(high ? 880 : 660)
      high = !high
      navigator.vibrate?.(300)
    }

    tick()
    this.timer = setInterval(tick, 400)
    this.render()
  },

  stop() {
    clearInterval(this.timer)
    this.timer = null
    navigator.vibrate?.(0)
    this.render()
  },

  render() {
    const muted = this.on && ctx?.state !== "running"
    this.toggleBtn.className = `btn btn-sm ${muted ? "btn-warning" : this.on ? "btn-primary" : "btn-soft"}`
    this.toggleBtn.innerHTML = muted
      ? `<span class="hero-speaker-x-mark size-4"></span> Alarm muted, tap to arm`
      : this.on
        ? `<span class="hero-bell-alert size-4"></span> Dog alarm on`
        : `<span class="hero-bell-slash size-4"></span> Dog alarm off`
    this.stopBtn.classList.toggle("hidden", !this.timer)
    this.volumeBox.hidden = !this.on
  },
}
