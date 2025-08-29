defmodule ApiBots.Actions.HandleApiResponse do
  @moduledoc """
  Jido Action that processes API responses from external services.
  
  Handles different response types:
  - Success responses (2xx) - Parse JSON and extract data
  - Rate limit responses (429) - Return retry signal
  - Client errors (4xx) - Return error with details
  - Server errors (5xx) - Already handled by retry middleware
  
  Input: State with API response data
  Output: State with parsed response data or error details
  """
  
  use Jido.Action,
    name: "handle_api_response",
    description: "Processes and parses API responses"

  require Logger

  @impl true
  def run(%{last_response: response} = state, _context) do
    Logger.info("HandleApiResponse: Processing response with status #{response.status}")
    
    case handle_response_by_status(response) do
      {:ok, parsed_data} ->
        updated_state = Map.put(state, :parsed_response, parsed_data)
        Logger.info("HandleApiResponse: Successfully parsed response")
        {:ok, updated_state}
        
      {:error, reason} = error ->
        _updated_state = Map.put(state, :error_details, reason)
        Logger.error("HandleApiResponse failed: #{inspect(reason)}")
        error
    end
  end

  def run(_state, _context) do
    Logger.error("HandleApiResponse: No API response found in state")
    {:error, "No API response available to handle"}
  end

  defp handle_response_by_status(%Tesla.Env{status: status, body: body} = response) when status in 200..299 do
    # Success response - parse the body
    case parse_response_body(body, response) do
      {:ok, parsed_body} ->
        result = %{
          status: status,
          headers: response.headers,
          data: parsed_body,
          success: true
        }
        {:ok, result}
        
      {:error, parse_error} ->
        {:error, %{
          type: :parse_error,
          status: status,
          message: "Failed to parse response body",
          details: parse_error,
          raw_body: body
        }}
    end
  end

  defp handle_response_by_status(%Tesla.Env{status: 429} = response) do
    # Rate limited - extract retry information if available
    retry_after = get_retry_after_header(response.headers)
    
    {:error, %{
      type: :rate_limited,
      status: 429,
      message: "API rate limit exceeded",
      retry_after_seconds: retry_after,
      headers: response.headers
    }}
  end

  defp handle_response_by_status(%Tesla.Env{status: status, body: body} = response) when status in 400..499 do
    # Client error - parse error details if available
    parsed_error = case parse_response_body(body, response) do
      {:ok, parsed_body} -> parsed_body
      {:error, _} -> body
    end
    
    {:error, %{
      type: :client_error,
      status: status,
      message: "Client error (#{status})",
      error_details: parsed_error,
      headers: response.headers
    }}
  end

  defp handle_response_by_status(%Tesla.Env{status: status, body: body} = response) when status in 500..599 do
    # Server error - should have been handled by retry middleware, but capture details
    {:error, %{
      type: :server_error,
      status: status,
      message: "Server error (#{status})",
      error_details: body,
      headers: response.headers
    }}
  end

  defp handle_response_by_status(%Tesla.Env{status: status} = response) do
    # Unexpected status code
    {:error, %{
      type: :unexpected_status,
      status: status,
      message: "Unexpected response status: #{status}",
      headers: response.headers,
      body: response.body
    }}
  end

  defp parse_response_body(body, response) when is_binary(body) do
    content_type = get_content_type(response.headers)
    
    cond do
      String.contains?(content_type, "application/json") ->
        case Jason.decode(body) do
          {:ok, json} -> {:ok, json}
          {:error, error} -> {:error, "Invalid JSON: #{inspect(error)}"}
        end
        
      String.contains?(content_type, "text/") ->
        {:ok, %{text: body, content_type: content_type}}
        
      String.contains?(content_type, "application/xml") ->
        # For XML responses, return as text for now
        # In production, you might want to parse XML with a library like SweetXML
        {:ok, %{xml: body, content_type: content_type}}
        
      true ->
        # Unknown content type, return as-is
        {:ok, %{data: body, content_type: content_type}}
    end
  end

  defp parse_response_body(body, _response) when is_map(body) do
    # Body is already parsed (likely by Tesla.Middleware.JSON)
    {:ok, body}
  end

  defp parse_response_body(body, _response) do
    # Body is some other type, wrap it
    {:ok, %{data: body}}
  end

  defp get_content_type(headers) do
    headers
    |> Enum.find(fn {name, _value} -> String.downcase(name) == "content-type" end)
    |> case do
      {_, content_type} -> String.downcase(content_type)
      nil -> "application/octet-stream"
    end
  end

  defp get_retry_after_header(headers) do
    headers
    |> Enum.find(fn {name, _value} -> String.downcase(name) == "retry-after" end)
    |> case do
      {_, value} -> 
        case Integer.parse(value) do
          {seconds, ""} -> seconds
          _ -> nil
        end
      nil -> nil
    end
  end
end