defmodule ApiBots.SignalSubscriber do
  @moduledoc """
  Subscribes to Jido signals and broadcasts them via Phoenix PubSub for real-time UI updates.
  
  This creates a bridge between the Jido agent layer and the Phoenix interface layer,
  maintaining the decoupled architecture while enabling real-time observability.
  """
  
  use GenServer
  require Logger

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    # Subscribe to all bot-related signals from Jido
    case :jido_signal.subscribe("bot.**") do
      :ok -> 
        Logger.info("SignalSubscriber: Successfully subscribed to bot signals")
        {:ok, %{}}
      error ->
        Logger.error("SignalSubscriber: Failed to subscribe to signals: #{inspect(error)}")
        # For now, continue without Jido signals - might not be fully configured yet
        {:ok, %{}}
    end
  rescue
    # Handle case where Jido signals aren't available yet
    error ->
      Logger.warning("SignalSubscriber: Jido signals not available: #{inspect(error)}")
      {:ok, %{}}
  end

  @impl true
  def handle_info({:signal, signal}, state) do
    Logger.info("SignalSubscriber: Received signal: #{signal.type}")
    
    # Broadcast to Phoenix PubSub for LiveView updates
    Phoenix.PubSub.broadcast(
      ApiBots.PubSub,
      "bot_events",
      {:bot_signal, signal}
    )
    
    # Handle specific signal types for metrics/logging
    handle_signal_type(signal)
    
    {:noreply, state}
  end

  @impl true  
  def handle_info(other, state) do
    Logger.debug("SignalSubscriber: Received unknown message: #{inspect(other)}")
    {:noreply, state}
  end

  defp handle_signal_type(%{type: "bot.run.started", data: data}) do
    Logger.info("Bot run started: execution_log_id=#{Map.get(data, :execution_log_id)}")
    # Could emit telemetry events here
    # :telemetry.execute([:api_bots, :bot, :started], %{count: 1}, data)
  end

  defp handle_signal_type(%{type: "bot.run.completed", data: data}) do
    Logger.info("Bot run completed: execution_log_id=#{Map.get(data, :execution_log_id)}")
    # Could emit telemetry events here
    # :telemetry.execute([:api_bots, :bot, :completed], %{count: 1}, data)
  end

  defp handle_signal_type(%{type: "bot.run.failed", data: data}) do
    Logger.warning("Bot run failed: execution_log_id=#{Map.get(data, :execution_log_id)}, reason=#{Map.get(data, :reason)}")
    # Could emit telemetry events here
    # :telemetry.execute([:api_bots, :bot, :failed], %{count: 1}, data)
  end

  defp handle_signal_type(%{type: "bot.run.rate_limited", data: data}) do
    Logger.info("Bot run rate limited: execution_log_id=#{Map.get(data, :execution_log_id)}")
    # Could emit telemetry events here
    # :telemetry.execute([:api_bots, :bot, :rate_limited], %{count: 1}, data)
  end

  defp handle_signal_type(%{type: type}) do
    Logger.debug("Unhandled signal type: #{type}")
  end
end