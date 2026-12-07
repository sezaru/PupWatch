defmodule PupWatchWeb.TvLiveTest.FakeGo2rtc do
  import Plug.Conn

  def init(test_pid), do: test_pid

  def call(conn, test_pid) do
    conn = fetch_query_params(conn)
    send(test_pid, {:go2rtc, conn.request_path, conn.query_params["src"]})

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, ~s({"type":"answer","sdp":"v=0 answer"}))
  end
end

defmodule PupWatchWeb.TvLiveTest do
  use PupWatchWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  test "shows only the camera, without audio", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/tv")
    assert html =~ ~r/phx-hook="LiveVideo"[^>]*data-audio="false"/s
    refute html =~ "data-talk"
    refute html =~ "CastButton"
  end

  test "detections are pushed to the video hook", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/tv")
    send(view.pid, {:detection, [0.1, 0.2, 0.3, 0.4]})
    assert_push_event(view, "detection", %{box: [0.1, 0.2, 0.3, 0.4]})
  end

  test "status changes show on the badge", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/tv")
    send(view.pid, {:status, :dog_present})
    assert render(view) =~ "Dog detected"
  end

  test "WebRTC asks go2rtc for the TV stream", %{conn: conn} do
    port = Enum.random(40_000..49_000)

    start_supervised!(
      {Bandit, plug: {__MODULE__.FakeGo2rtc, self()}, port: port, ip: {127, 0, 0, 1}}
    )

    cam = Application.fetch_env!(:pup_watch, :camera)

    Application.put_env(
      :pup_watch,
      :camera,
      Keyword.put(cam, :go2rtc_url, "http://127.0.0.1:#{port}")
    )

    on_exit(fn -> Application.put_env(:pup_watch, :camera, cam) end)

    {:ok, view, _} = live(conn, ~p"/tv")
    render_hook(view, "webrtc_offer", %{"sdp" => "v=0 offer"})

    assert_receive {:go2rtc, "/api/webrtc", stream}
    assert stream == cam[:go2rtc_tv_stream]
    assert stream != cam[:go2rtc_stream]
  end
end
