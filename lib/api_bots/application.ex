defmodule ApiBots.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      ApiBotsWeb.Telemetry,
      ApiBots.Repo,
      {DNSCluster, query: Application.get_env(:api_bots, :dns_cluster_query) || :ignore},
      {Oban,
       AshOban.config(
         Application.fetch_env!(:api_bots, :ash_domains),
         Application.fetch_env!(:api_bots, Oban)
       )},
      {Phoenix.PubSub, name: ApiBots.PubSub},
      # Bot infrastructure
      {ApiBots.BotAgentSupervisor, []},
      ApiBots.SignalSubscriber,
      # Start to serve requests, typically the last entry
      ApiBotsWeb.Endpoint,
      {AshAuthentication.Supervisor, [otp_app: :api_bots]}
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: ApiBots.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    ApiBotsWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
