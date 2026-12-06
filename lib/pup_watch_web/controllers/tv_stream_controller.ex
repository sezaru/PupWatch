defmodule PupWatchWeb.TvStreamController do
  @moduledoc """
  go2rtc's HLS (H.264 + AAC in MPEG-TS) for a Chromecast's default media receiver, relayed so
  go2rtc's API stays on localhost. Playlists link their segments relatively, so they resolve
  back to this route unchanged.
  """
  use PupWatchWeb, :controller

  @hls_files ~w(playlist.m3u8 segment.ts init.mp4 segment.m4s)

  def master(conn, _params) do
    cam = Application.fetch_env!(:pup_watch, :camera)
    relay(conn, "/api/stream.m3u8", src: cam[:go2rtc_mp4_stream])
  end

  def hls(conn, %{"file" => file}) when file in @hls_files,
    do: relay(conn, "/api/hls/#{file}", Map.to_list(conn.query_params))

  def hls(conn, _params), do: send_resp(conn, 404, "")

  defp relay(conn, path, params) do
    cam = Application.fetch_env!(:pup_watch, :camera)

    case Req.get("#{cam[:go2rtc_url]}#{path}",
           params: params,
           decode_body: false,
           receive_timeout: 15_000,
           retry: false
         ) do
      {:ok, resp} ->
        conn
        |> put_resp_header("access-control-allow-origin", "*")
        |> put_resp_header("cache-control", "no-store")
        |> put_resp_content_type(content_type(resp), nil)
        |> send_resp(resp.status, resp.body)

      {:error, _} ->
        send_resp(conn, 502, "")
    end
  end

  defp content_type(resp),
    do: resp |> Req.Response.get_header("content-type") |> List.first("application/octet-stream")
end
