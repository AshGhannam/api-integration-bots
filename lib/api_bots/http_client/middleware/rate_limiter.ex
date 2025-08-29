defmodule ApiBots.HttpClient.Middleware.RateLimiter do
  @moduledoc """
  Tesla middleware for client-side rate limiting.
  
  Respects external API rate limits defined in Integration resources
  to avoid being blocked by external services.
  """
  
  @behaviour Tesla.Middleware
  
  use GenServer
  require Logger
  
  # State: %{integration_id => %{requests: [], limit: int, window: int}}
  
  def start_link(_) do
    GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  end
  
  def init(state) do
    {:ok, state}
  end
  
  def call(env, next, options) do
    integration_id = Map.get(options, :integration_id)
    rate_limit_info = Map.get(options, :rate_limit_info, %{})
    
    case check_rate_limit(integration_id, rate_limit_info) do
      :ok ->
        Tesla.run(env, next)
      {:wait, wait_time_ms} ->
        Logger.info("Rate limit reached for integration #{integration_id}, waiting #{wait_time_ms}ms")
        :timer.sleep(wait_time_ms)
        Tesla.run(env, next)
    end
  end
  
  defp check_rate_limit(nil, _), do: :ok
  defp check_rate_limit(_, %{}), do: :ok
  
  defp check_rate_limit(integration_id, %{requests: max_requests, per_seconds: window_seconds}) do
    GenServer.call(__MODULE__, {:check_limit, integration_id, max_requests, window_seconds * 1000})
  end
  
  def handle_call({:check_limit, integration_id, max_requests, window_ms}, _from, state) do
    now = System.monotonic_time(:millisecond)
    integration_state = Map.get(state, integration_id, %{requests: [], limit: max_requests, window: window_ms})
    
    # Filter out old requests outside the window
    recent_requests = Enum.filter(integration_state.requests, fn timestamp ->
      now - timestamp < window_ms
    end)
    
    result = if length(recent_requests) >= max_requests do
      # Find the oldest request and calculate wait time
      oldest_request = Enum.min(recent_requests)
      wait_time = window_ms - (now - oldest_request) + 100  # Add 100ms buffer
      {:wait, wait_time}
    else
      :ok
    end
    
    # Update state with current request timestamp
    updated_requests = [now | recent_requests]
    updated_integration_state = %{integration_state | requests: updated_requests}
    new_state = Map.put(state, integration_id, updated_integration_state)
    
    {:reply, result, new_state}
  end
end