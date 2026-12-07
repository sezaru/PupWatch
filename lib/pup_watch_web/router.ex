defmodule PupWatchWeb.Router do
  use PupWatchWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {PupWatchWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", PupWatchWeb do
    pipe_through :browser

    live "/", LiveLive
    live "/recordings", RecordingsLive
    live "/tv", TvLive
    get "/live.mp4", LiveStreamController, :show
    get "/clips/:id", ClipController, :clip
    get "/thumbs/:id", ClipController, :thumb
  end

  # Fetched by the Chromecast itself: no session, no CSRF, any Accept.
  scope "/tv", PupWatchWeb do
    get "/stream.m3u8", TvStreamController, :playlist
    get "/:file", TvStreamController, :segment
  end

  scope "/api", PupWatchWeb.Api do
    pipe_through :api

    get "/events", EventsController, :stream
  end

  # Enable LiveDashboard in development
  if Application.compile_env(:pup_watch, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: PupWatchWeb.Telemetry
    end
  end
end
