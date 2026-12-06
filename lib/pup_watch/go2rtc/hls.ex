defmodule PupWatch.Go2rtc.Hls do
  @moduledoc """
  One go2rtc HLS session per viewer behind a single stable playlist URL. go2rtc drops a session
  5 s after its last request, sooner than a Chromecast starts playing a URL that catt resolved
  through yt-dlp, so session ids never reach the client: an expired one is replaced unseen.
  """
  use Agent

  def start_link(_), do: Agent.start_link(fn -> %{} end, name: __MODULE__)

  @doc "The live media playlist for `viewer`; segment URIs are relative to `/tv/`."
  def playlist(viewer) do
    with :expired <- viewer |> session() |> fetch_playlist(),
         {:ok, id} <- new_session() do
      Agent.update(__MODULE__, &Map.put(&1, viewer, id))
      fetch_playlist(id)
    end
  end

  def segment(params), do: get("/api/hls/segment.ts", params)

  defp session(viewer), do: Agent.get(__MODULE__, &Map.get(&1, viewer))

  defp fetch_playlist(nil), do: :expired

  defp fetch_playlist(id) do
    case get("/api/hls/playlist.m3u8", id: id) do
      {:ok, %{status: 200, body: body}} ->
        {:ok, String.replace(body, ~r/^(?=[^#\s])/m, "hls/")}

      _ ->
        :expired
    end
  end

  defp new_session do
    cam = Application.fetch_env!(:pup_watch, :camera)

    with {:ok, %{status: 200, body: body}} <-
           get("/api/stream.m3u8", src: cam[:go2rtc_mp4_stream]),
         [_, id] <- Regex.run(~r/playlist\.m3u8\?id=(\w+)/, body) do
      {:ok, id}
    else
      other -> {:error, other}
    end
  end

  defp get(path, params) do
    cam = Application.fetch_env!(:pup_watch, :camera)

    Req.get("#{cam[:go2rtc_url]}#{path}",
      params: params,
      decode_body: false,
      receive_timeout: 15_000,
      retry: false
    )
  end
end
