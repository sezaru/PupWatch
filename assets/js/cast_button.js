// Opens PupWatch's /tv page on a Chromecast through DashCast, a public receiver that
// loads any URL; the TV then plays WebRTC itself, about as live as a phone. Google's
// Cast sender only exists in Chrome, so other browsers never see the button.
const SDK = "https://www.gstatic.com/cv/js/sender/v1/cast_sender.js?loadCastFramework=1"
const DASHCAST_APP_ID = "84912283"
const DASHCAST_NS = "urn:x-cast:com.madmod.dashcast"

let sdk

const loadSdk = () =>
  (sdk ||= new Promise(resolve => {
    if (!window.chrome) return resolve(false)
    window.__onGCastApiAvailable = resolve
    const script = document.createElement("script")
    script.src = SDK
    script.onerror = () => resolve(false)
    document.head.append(script)
  }))

export const CastButton = {
  mounted() {
    this.button = this.el.querySelector("button")
    this.button.addEventListener("click", () => this.toggle())
    loadSdk().then(ok => ok && !this.gone && this.setup())
  },

  destroyed() {
    this.gone = true
    this.context?.removeEventListener(cast.framework.CastContextEventType.CAST_STATE_CHANGED, this.onState)
  },

  setup() {
    this.context = cast.framework.CastContext.getInstance()
    this.context.setOptions({
      receiverApplicationId: DASHCAST_APP_ID,
      autoJoinPolicy: chrome.cast.AutoJoinPolicy.ORIGIN_SCOPED,
    })
    this.onState = () => this.render()
    this.context.addEventListener(cast.framework.CastContextEventType.CAST_STATE_CHANGED, this.onState)
    this.render()
  },

  async toggle() {
    if (this.context.getCastState() === cast.framework.CastState.CONNECTED) {
      return this.context.endCurrentSession(true)
    }
    // Resolves with an error code or rejects, depending on the SDK; a session is what counts.
    await this.context.requestSession().catch(() => {})
    const session = this.context.getCurrentSession()
    if (!session) return
    // force: navigate the TV to the page instead of framing it, which PupWatch forbids.
    // DashCast stops listening once it has navigated, so Stop casting relaunches it.
    const url = this.el.dataset.url || `${location.origin}/tv`
    session
      .sendMessage(DASHCAST_NS, {url, force: true, reload: false, reload_time: 0})
      .catch(e => console.error("cast load failed", e))
  },

  render() {
    const state = this.context.getCastState()
    const on = state === cast.framework.CastState.CONNECTED
    this.el.hidden = state === cast.framework.CastState.NO_DEVICES_AVAILABLE
    this.button.className = `btn btn-sm ${on ? "btn-primary" : "btn-soft"}`
    this.button.innerHTML = on
      ? `<span class="hero-tv size-4"></span> Stop casting`
      : `<span class="hero-tv size-4"></span> Cast to TV`
  },
}
