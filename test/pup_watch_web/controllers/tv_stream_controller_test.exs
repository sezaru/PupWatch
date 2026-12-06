defmodule PupWatchWeb.TvStreamControllerTest.FakeGo2rtc do
  use Plug.Router
  plug :fetch_query_params
  plug :match
  plug :dispatch

  def start_link,
    do: Agent.start_link(fn -> %{issued: 0, live: MapSet.new()} end, name: __MODULE__)

  def expire_all, do: Agent.update(__MODULE__, &%{&1 | live: MapSet.new()})
  def issued, do: Agent.get(__MODULE__, & &1.issued)

  get "/api/stream.m3u8" do
    "tapo_mp4" = conn.query_params["src"]

    id =
      Agent.get_and_update(__MODULE__, fn s ->
        id = "s#{s.issued + 1}"
        {id, %{s | issued: s.issued + 1, live: MapSet.put(s.live, id)}}
      end)

    send_resp(conn, 200, "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nhls/playlist.m3u8?id=#{id}\n")
  end

  get "/api/hls/playlist.m3u8" do
    id = conn.query_params["id"]

    if Agent.get(__MODULE__, &MapSet.member?(&1.live, id)) do
      send_resp(
        conn,
        200,
        "#EXTM3U\n#EXT-X-TARGETDURATION:1\n#EXTINF:0.500,\nsegment.ts?id=#{id}&n=0\n"
      )
    else
      send_resp(conn, 404, "404 page not found")
    end
  end

  get "/api/hls/segment.ts" do
    %{"id" => _, "n" => n} = conn.query_params

    conn
    |> put_resp_content_type("video/mp2t", nil)
    |> send_resp(200, <<0x47, String.to_integer(n)>>)
  end

  match(_, do: send_resp(conn, 404, "404 page not found"))
end

defmodule PupWatchWeb.TvStreamControllerTest do
  use PupWatchWeb.ConnCase, async: false

  alias __MODULE__.FakeGo2rtc

  setup do
    port = 40_000 + :rand.uniform(9_000)
    start_supervised!(%{id: FakeGo2rtc, start: {FakeGo2rtc, :start_link, []}})
    start_supervised!({Bandit, plug: FakeGo2rtc, port: port, ip: {127, 0, 0, 1}})
    cam = Application.fetch_env!(:pup_watch, :camera)

    Application.put_env(
      :pup_watch,
      :camera,
      Keyword.put(cam, :go2rtc_url, "http://127.0.0.1:#{port}")
    )

    on_exit(fn -> Application.put_env(:pup_watch, :camera, cam) end)
  end

  defp playlist(ip) do
    conn = build_conn() |> Map.put(:remote_ip, ip) |> get(~p"/tv/stream.m3u8")
    {response(conn, 200), conn}
  end

  test "the stable URL is the media playlist itself, open to the Chromecast" do
    {body, conn} = playlist({192, 168, 1, 50})
    assert body =~ "\nhls/segment.ts?id=s1&n=0\n"
    refute body =~ "hls/hls/"
    assert get_resp_header(conn, "content-type") == ["application/vnd.apple.mpegurl"]
    assert get_resp_header(conn, "access-control-allow-origin") == ["*"]
  end

  test "a viewer keeps its go2rtc session across polls; another viewer gets its own" do
    playlist({192, 168, 1, 50})
    {body, _} = playlist({192, 168, 1, 50})
    assert body =~ "id=s1&"
    {other, _} = playlist({192, 168, 1, 60})
    assert other =~ "id=s2&"
    assert FakeGo2rtc.issued() == 2
  end

  test "an expired session is replaced without the viewer noticing" do
    playlist({192, 168, 1, 50})
    FakeGo2rtc.expire_all()
    {body, _} = playlist({192, 168, 1, 50})
    assert body =~ "id=s2&"
  end

  test "viewers behind HAProxy are told apart by x-forwarded-for" do
    for ip <- ["10.0.0.7", "10.0.0.8"] do
      build_conn()
      |> put_req_header("x-forwarded-for", ip)
      |> get(~p"/tv/stream.m3u8")
      |> response(200)
    end

    assert FakeGo2rtc.issued() == 2
  end

  test "relays segments byte for byte", %{conn: conn} do
    conn = get(conn, "/tv/hls/segment.ts?id=s1&n=7")
    assert response(conn, 200) == <<0x47, 7>>
    assert get_resp_header(conn, "content-type") == ["video/mp2t"]
  end
end
