defmodule PupWatchWeb.TvStreamController do
  @moduledoc """
  The live camera as HLS (H.264 + AAC in MPEG-TS) for a Chromecast's default media receiver,
  relayed so go2rtc's API stays on localhost.
  """
  use PupWatchWeb, :controller

  alias PupWatch.Go2rtc.Hls

  def playlist(conn, _params) do
    case Hls.playlist(viewer(conn)) do
      {:ok, body} -> send_media(conn, 200, "application/vnd.apple.mpegurl", body)
      _ -> send_resp(conn, 502, "")
    end
  end

  def segment(conn, params) do
    case Hls.segment(Map.take(params, ~w(id n))) do
      {:ok, %{status: 200, body: body}} -> send_media(conn, 200, "video/mp2t", body)
      {:ok, %{status: status}} -> send_resp(conn, status, "")
      {:error, _} -> send_resp(conn, 502, "")
    end
  end

  # Behind HAProxy every viewer shares its address.
  defp viewer(conn) do
    case get_req_header(conn, "x-forwarded-for") do
      [forwarded | _] -> forwarded |> String.split(",") |> hd() |> String.trim()
      [] -> conn.remote_ip |> :inet.ntoa() |> to_string()
    end
  end

  defp send_media(conn, status, type, body) do
    conn
    |> put_resp_header("access-control-allow-origin", "*")
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_content_type(type, nil)
    |> send_resp(status, body)
  end
end
