defmodule PupWatchWeb.TvStreamControllerTest do
  use PupWatchWeb.ConnCase, async: false

  @moduletag timeout: 60_000

  setup do
    dir = Path.join(System.tmp_dir!(), "pupwatch-tv-test-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    clip = Path.join(dir, "camera.mkv")

    {_, 0} =
      System.cmd(
        "ffmpeg",
        ~w(-loglevel error -f lavfi -i testsrc=size=320x240:rate=15
        -f lavfi -i sine=r=8000 -t 6 -c:v libx264 -g 30 -c:a pcm_alaw -y) ++ [clip]
      )

    :ok = Supervisor.terminate_child(PupWatch.Supervisor, PupWatch.Tv)
    start_supervised!({PupWatch.Tv, source: clip, dir: Path.join(dir, "hls")})

    on_exit(fn ->
      Supervisor.restart_child(PupWatch.Supervisor, PupWatch.Tv)
      File.rm_rf!(dir)
    end)
  end

  test "serves ffmpeg's live playlist and its segments to the Chromecast", %{conn: conn} do
    conn = get(conn, ~p"/tv/stream.m3u8")
    playlist = response(conn, 200)
    assert get_resp_header(conn, "content-type") == ["application/vnd.apple.mpegurl"]
    assert get_resp_header(conn, "access-control-allow-origin") == ["*"]
    assert playlist =~ "#EXT-X-INDEPENDENT-SEGMENTS"
    [segment | _] = Regex.run(~r/^stream\d+\.ts$/m, playlist)

    conn = get(build_conn(), "/tv/#{segment}")
    assert <<0x47, _::binary>> = response(conn, 200)
    assert get_resp_header(conn, "content-type") == ["video/mp2t"]
  end

  test "only segment files are served", %{conn: conn} do
    assert conn |> get("/tv/camera.mkv") |> response(404) == ""
  end
end
