defmodule PupWatch.Tv do
  @moduledoc """
  The live camera as plain HLS for a Chromecast: while anyone watches, one ffmpeg cuts 2 s
  keyframe-aligned MPEG-TS segments into a temp dir, and it stops once nobody has asked for a
  while. go2rtc's own HLS serves whatever arrived since the last request as a segment, which
  the Chromecast's player rejects (TS) or stalls on (fMP4).
  """
  use GenServer
  require Logger

  @idle_ms 30_000
  @segment ~r/\Astream\d+\.ts\z/

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @doc "The live playlist; starts ffmpeg if needed and waits for its first segments."
  def playlist,
    do: GenServer.call(__MODULE__, :watch) |> Path.join("stream.m3u8") |> await(15_000)

  def segment(name) do
    if name =~ @segment,
      do: GenServer.call(__MODULE__, :watch) |> Path.join(name) |> File.read(),
      else: {:error, :enoent}
  end

  @impl true
  def init(opts) do
    Process.flag(:trap_exit, true)
    :timer.send_interval(div(@idle_ms, 3), :reap)

    {:ok,
     %{
       source: Keyword.fetch!(opts, :source),
       dir: Keyword.get(opts, :dir, Path.join(System.tmp_dir!(), "pupwatch-tv")),
       port: nil,
       last: 0
     }}
  end

  @impl true
  def handle_call(:watch, _from, s) do
    s = if s.port, do: s, else: start(s)
    {:reply, s.dir, %{s | last: now()}}
  end

  @impl true
  def handle_info(:reap, %{port: port} = s) when port != nil do
    if now() - s.last > @idle_ms, do: {:noreply, stop(s)}, else: {:noreply, s}
  end

  def handle_info({port, {:exit_status, code}}, %{port: port} = s) do
    Logger.warning("tv: ffmpeg exited #{code}")
    {:noreply, %{s | port: nil}}
  end

  def handle_info({:kill, os_pid}, s) do
    System.cmd("kill", ["-9", "#{os_pid}"], stderr_to_stdout: true)
    {:noreply, s}
  end

  def handle_info(_, s), do: {:noreply, s}

  @impl true
  def terminate(_, %{port: port}) when port != nil do
    {:os_pid, os_pid} = Port.info(port, :os_pid)
    Port.command(port, "q")

    receive do
      {^port, {:exit_status, _}} -> :ok
    after
      5_000 -> System.cmd("kill", ["-9", "#{os_pid}"], stderr_to_stdout: true)
    end
  catch
    _, _ -> :ok
  end

  def terminate(_, _), do: :ok

  defp start(s) do
    File.rm_rf!(s.dir)
    File.mkdir_p!(s.dir)

    port =
      Port.open({:spawn_executable, System.find_executable("ffmpeg")}, [
        :binary,
        :exit_status,
        args: args(s.source, Path.join(s.dir, "stream.m3u8"))
      ])

    %{s | port: port}
  end

  defp stop(%{port: port} = s) do
    {:os_pid, os_pid} = Port.info(port, :os_pid)
    Port.command(port, "q")
    Process.send_after(self(), {:kill, os_pid}, 5_000)
    %{s | port: nil}
  catch
    _, _ -> %{s | port: nil}
  end

  defp await(path, ms) do
    case File.read(path) do
      {:error, _} when ms > 0 ->
        Process.sleep(250)
        await(path, ms - 250)

      result ->
        result
    end
  end

  defp now, do: System.monotonic_time(:millisecond)

  # The Chromecast plays the camera's 8 kHz audio for a while and then stalls; 48 kHz holds.
  defp args(source, out) do
    input =
      if String.starts_with?(source, "rtsp"),
        do: ["-rtsp_transport", "tcp", "-i", source],
        else: ["-re", "-i", source]

    ["-hide_banner", "-loglevel", "error"] ++
      input ++
      ["-map", "0:v", "-map", "0:a?", "-c:v", "copy"] ++
      ["-c:a", "aac", "-ar", "48000", "-b:a", "64k"] ++
      ["-f", "hls", "-hls_time", "2", "-hls_list_size", "6"] ++
      ["-hls_flags", "delete_segments+independent_segments+temp_file", out]
  end
end
