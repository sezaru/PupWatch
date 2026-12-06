defmodule PupWatchWeb.TvStreamControllerTest.FakeGo2rtc do
  use Plug.Router
  plug :fetch_query_params
  plug :match
  plug :dispatch

  get "/api/stream.m3u8" do
    conn
    |> put_resp_content_type("application/vnd.apple.mpegurl", nil)
    |> send_resp(200, "#EXTM3U\nhls/playlist.m3u8?id=abc&src=#{conn.query_params["src"]}\n")
  end

  get "/api/hls/segment.ts" do
    %{"id" => "abc", "n" => n} = conn.query_params

    conn
    |> put_resp_content_type("video/mp2t", nil)
    |> send_resp(200, <<0x47, String.to_integer(n)>>)
  end

  match(_, do: send_resp(conn, 404, "404 page not found"))
end

defmodule PupWatchWeb.TvStreamControllerTest do
  use PupWatchWeb.ConnCase, async: false

  setup do
    port = 40_000 + :rand.uniform(9_000)
    start_supervised!({Bandit, plug: __MODULE__.FakeGo2rtc, port: port, ip: {127, 0, 0, 1}})
    cam = Application.fetch_env!(:pup_watch, :camera)

    Application.put_env(
      :pup_watch,
      :camera,
      Keyword.put(cam, :go2rtc_url, "http://127.0.0.1:#{port}")
    )

    on_exit(fn -> Application.put_env(:pup_watch, :camera, cam) end)
  end

  test "relays go2rtc's master playlist for the AAC stream, open to the Chromecast", %{conn: conn} do
    conn = get(conn, ~p"/tv/stream.m3u8")
    assert response(conn, 200) == "#EXTM3U\nhls/playlist.m3u8?id=abc&src=tapo_mp4\n"
    assert get_resp_header(conn, "content-type") == ["application/vnd.apple.mpegurl"]
    assert get_resp_header(conn, "access-control-allow-origin") == ["*"]
  end

  test "relays segments byte for byte with their query", %{conn: conn} do
    conn = get(conn, "/tv/hls/segment.ts?id=abc&n=7")
    assert response(conn, 200) == <<0x47, 7>>
    assert get_resp_header(conn, "content-type") == ["video/mp2t"]
  end

  test "passes go2rtc's 404 for an expired session through", %{conn: conn} do
    assert conn |> get("/tv/hls/playlist.m3u8?id=gone") |> response(404)
  end

  test "only HLS files reach go2rtc", %{conn: conn} do
    assert conn |> get("/tv/hls/streams") |> response(404) == ""
  end
end
