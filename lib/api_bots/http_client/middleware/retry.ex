defmodule ApiBots.HttpClient.Middleware.Retry do
  @moduledoc """
  Tesla middleware for retry logic with exponential backoff.
  
  Automatically retries failed requests for transient errors:
  - Network timeouts
  - 5xx server errors  
  - 429 rate limit responses
  - DNS resolution failures
  """
  
  @behaviour Tesla.Middleware
  
  require Logger
  
  @default_max_retries 3
  @default_base_delay_ms 1000
  @default_max_delay_ms 30_000
  
  def call(env, next, options) do
    max_retries = Keyword.get(options, :max_retries, @default_max_retries)
    base_delay = Keyword.get(options, :base_delay_ms, @default_base_delay_ms)
    max_delay = Keyword.get(options, :max_delay_ms, @default_max_delay_ms)
    
    attempt_request(env, next, max_retries, base_delay, max_delay, 0)
  end
  
  defp attempt_request(env, next, max_retries, base_delay, max_delay, attempt) do
    case Tesla.run(env, next) do
      {:ok, %Tesla.Env{status: status} = response} when status in [200, 201, 202, 204] ->
        # Success - return immediately
        {:ok, response}
        
      {:ok, %Tesla.Env{status: status} = _response} when status in [429] ->
        # Rate limited - check for retry
        handle_retry(env, next, max_retries, base_delay, max_delay, attempt, "Rate limited (429)")
        
      {:ok, %Tesla.Env{status: status} = _response} when status >= 500 ->
        # Server error - check for retry  
        handle_retry(env, next, max_retries, base_delay, max_delay, attempt, "Server error (#{status})")
        
      {:ok, %Tesla.Env{} = response} ->
        # Client error (4xx except 429) - don't retry
        Logger.warning("Non-retryable client error: #{response.status}")
        {:ok, response}
        
      {:error, reason} = error ->
        # Network/connection error - check for retry
        if retryable_error?(reason) do
          handle_retry(env, next, max_retries, base_delay, max_delay, attempt, "Network error: #{inspect(reason)}")
        else
          Logger.error("Non-retryable error: #{inspect(reason)}")
          error
        end
    end
  end
  
  defp handle_retry(env, next, max_retries, base_delay, max_delay, attempt, reason) do
    if attempt < max_retries do
      delay = calculate_delay(attempt, base_delay, max_delay)
      Logger.info("#{reason}, retrying in #{delay}ms (attempt #{attempt + 1}/#{max_retries})")
      
      :timer.sleep(delay)
      attempt_request(env, next, max_retries, base_delay, max_delay, attempt + 1)
    else
      Logger.error("Max retries (#{max_retries}) exceeded. #{reason}")
      {:error, {:max_retries_exceeded, reason}}
    end
  end
  
  defp calculate_delay(attempt, base_delay, max_delay) do
    # Exponential backoff with jitter
    exponential_delay = base_delay * :math.pow(2, attempt)
    jitter = :rand.uniform(1000)  # Add up to 1 second of jitter
    
    (exponential_delay + jitter)
    |> round()
    |> min(max_delay)
  end
  
  defp retryable_error?(:timeout), do: true
  defp retryable_error?(:connect_timeout), do: true
  defp retryable_error?(:recv_timeout), do: true
  defp retryable_error?({:failed_connect, _}), do: true
  defp retryable_error?({:tls_alert, _}), do: true
  defp retryable_error?(:nxdomain), do: true
  defp retryable_error?(_), do: false
end