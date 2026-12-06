// Sends the camera to a Chromecast as HLS, which the TV then pulls from /tv itself. Google's
// Cast sender only exists in Chrome, so other browsers never see the button.
const SDK = "https://www.gstatic.com/cv/js/sender/v1/cast_sender.js?loadCastFramework=1"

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
      receiverApplicationId: chrome.cast.media.DEFAULT_MEDIA_RECEIVER_APP_ID,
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
    const media = new chrome.cast.media.MediaInfo(
      this.el.dataset.url || `${location.origin}/tv/stream.m3u8`,
      "application/x-mpegurl",
    )
    media.streamType = chrome.cast.media.StreamType.LIVE
    media.hlsSegmentFormat = chrome.cast.media.HlsSegmentFormat.TS
    media.hlsVideoSegmentFormat = chrome.cast.media.HlsVideoSegmentFormat.MPEG2_TS
    media.metadata = new chrome.cast.media.GenericMediaMetadata()
    media.metadata.title = "PupWatch"
    const request = new chrome.cast.media.LoadRequest(media)
    request.autoplay = true
    session.loadMedia(request).catch(e => console.error("cast load failed", e))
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
