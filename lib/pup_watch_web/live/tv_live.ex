defmodule PupWatchWeb.TvLive do
  @moduledoc "Full-screen camera for a TV; DashCast navigates the Chromecast here."
  use PupWatchWeb, :live_view

  import PupWatchWeb.CameraComponents

  alias PupWatch.{Go2rtc, Monitor}
  alias PupWatch.Detection.Detector

  require Logger

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(PupWatch.PubSub, Detector.topic())

    status = Monitor.camera_status!()
    {:ok, assign(socket, page_title: "PupWatch TV", status: status.state, since: status.since)}
  end

  @impl true
  def handle_event("webrtc_offer", %{"sdp" => sdp}, socket) do
    stream = Application.fetch_env!(:pup_watch, :camera)[:go2rtc_tv_stream]

    case Go2rtc.webrtc_answer(sdp, stream) do
      {:ok, answer} -> {:reply, %{sdp: answer}, socket}
      {:error, reason} -> {:reply, %{error: inspect(reason)}, socket}
    end
  end

  def handle_event("rtc_stats", stats, socket) do
    Logger.info("tv rtc_stats " <> Jason.encode!(stats))
    {:noreply, socket}
  end

  @impl true
  def handle_info({:status, status}, socket),
    do: {:noreply, assign(socket, status: status, since: DateTime.utc_now())}

  def handle_info({:detection, box}, socket),
    do: {:noreply, push_event(socket, "detection", %{box: box})}

  def handle_info(_, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <div class="fixed inset-0 bg-black overflow-hidden">
      <div
        id="tv-video"
        phx-hook="LiveVideo"
        phx-update="ignore"
        data-audio="false"
        class="absolute inset-0"
      >
        <video autoplay playsinline muted class="w-full h-full object-contain"></video>
        <div data-connecting class="absolute inset-0 grid place-items-center text-white/70 text-2xl">
          Connecting…
        </div>
      </div>
      <div class="absolute top-6 right-6 pointer-events-none">
        <.status_badge status={@status} since={@since} class="badge-lg" />
      </div>
    </div>
    """
  end
end
