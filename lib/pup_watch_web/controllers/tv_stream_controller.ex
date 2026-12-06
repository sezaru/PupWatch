defmodule PupWatchWeb.TvStreamController do
  @moduledoc "The live camera as HLS for a Chromecast's default media receiver."
  use PupWatchWeb, :controller

  alias PupWatch.Tv

  def playlist(conn, _params) do
    case Tv.playlist() do
      {:ok, body} -> send_media(conn, "application/vnd.apple.mpegurl", body)
      {:error, _} -> send_resp(conn, 503, "")
    end
  end

  def segment(conn, %{"file" => file}) do
    case Tv.segment(file) do
      {:ok, body} -> send_media(conn, "video/mp2t", body)
      {:error, _} -> send_resp(conn, 404, "")
    end
  end

  defp send_media(conn, type, body) do
    conn
    |> put_resp_header("access-control-allow-origin", "*")
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_content_type(type, nil)
    |> send_resp(200, body)
  end
end
