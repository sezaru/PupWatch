defmodule PupWatchWeb.CameraComponents do
  use PupWatchWeb, :html

  @toggles [
    auto_track: "Follow motion",
    privacy: "Privacy mode (lens off)",
    led: "Status LED",
    alarm: "Camera alarm on detection",
    motion_detection: "Camera motion alerts",
    person_detection: "Camera person alerts",
    pet_detection: "Camera pet alerts"
  ]

  @volumes [mic_volume: "Microphone", speaker_volume: "Speaker (talk)"]

  def label(:night_vision), do: "night vision"
  def label(:mic_volume), do: "microphone volume"
  def label(:speaker_volume), do: "speaker volume"
  def label(name), do: @toggles |> Keyword.fetch!(name) |> String.downcase()

  attr :settings, :any, required: true
  attr :siren, :boolean, required: true

  def camera_settings(assigns) do
    assigns = assign(assigns, toggles: @toggles, volumes: @volumes)

    ~H"""
    <section class="card bg-base-200">
      <div class="card-body gap-3 p-4">
        <div class="flex items-center justify-between">
          <h2 class="card-title text-base">Camera</h2>
          <button
            :if={is_map(@settings) and @settings[:siren] == :available}
            type="button"
            phx-click="siren"
            class={[
              "btn btn-sm",
              if(@siren, do: "btn-error animate-pulse", else: "btn-outline btn-error")
            ]}
          >
            <.icon name="hero-megaphone" class="size-4" /> {if @siren, do: "Stop siren", else: "Siren"}
          </button>
        </div>

        <p :if={is_nil(@settings)} class="text-sm text-base-content/60">
          <span class="loading loading-spinner loading-xs"></span> Connecting to the camera…
        </p>
        <p :if={@settings == :error} class="text-sm text-warning">Camera settings unavailable.</p>

        <div :if={is_map(@settings)} class="grid sm:grid-cols-2 gap-x-6 gap-y-2">
          <label
            :for={{name, text} <- @toggles}
            :if={is_boolean(@settings[name])}
            class="flex items-center justify-between gap-3 cursor-pointer"
          >
            <span class="text-sm">{text}</span>
            <input
              type="checkbox"
              class="toggle toggle-sm toggle-primary"
              checked={@settings[name]}
              phx-click="setting"
              phx-value-name={name}
              phx-value-to={to_string(!@settings[name])}
            />
          </label>

          <div
            :if={is_binary(@settings[:night_vision])}
            class="flex items-center justify-between gap-3"
          >
            <span class="text-sm">Night vision</span>
            <div class="join">
              <button
                :for={mode <- ~w(auto on off)}
                type="button"
                phx-click="setting"
                phx-value-name="night_vision"
                phx-value-to={mode}
                class={["btn btn-xs join-item", @settings[:night_vision] == mode && "btn-primary"]}
              >
                {mode}
              </button>
            </div>
          </div>
        </div>
        <form
          :if={is_map(@settings) and Enum.any?(@volumes, fn {n, _} -> is_integer(@settings[n]) end)}
          id="camera-volumes"
          phx-change="volume"
          class="grid sm:grid-cols-2 gap-x-6 gap-y-2"
        >
          <label
            :for={{name, text} <- @volumes}
            :if={is_integer(@settings[name])}
            class="flex items-center gap-3"
          >
            <span class="text-sm w-28 shrink-0">{text}</span>
            <input
              type="range"
              min="0"
              max="100"
              step="5"
              name={name}
              value={@settings[name]}
              phx-debounce="400"
              class="range range-xs range-primary"
            />
            <span class="text-xs tabular-nums w-8 text-right">{@settings[name]}</span>
          </label>
        </form>
      </div>
    </section>
    """
  end

  attr :status, :atom, required: true
  attr :since, :any, required: true
  attr :class, :string, default: nil

  def status_badge(assigns) do
    ~H"""
    <span :if={@status == :dog_present} class={["badge badge-error gap-1 animate-pulse", @class]}>
      <span class="hero-video-camera-mini size-4"></span>
      Dog detected · REC
      <span id="rec-elapsed" phx-hook="Elapsed" data-since={DateTime.to_iso8601(@since)}></span>
    </span>
    <span :if={@status == :watching} class={["badge badge-neutral gap-1", @class]}>
      <span class="hero-eye-mini size-4"></span> Watching
    </span>
    <span :if={@status == :offline} class={["badge badge-warning gap-1", @class]}>
      <span class="hero-signal-slash-mini size-4"></span> Detector offline
    </span>
    """
  end
end
