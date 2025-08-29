defmodule ApiBots.Actions.MakeApiRequest do
  @moduledoc """
  Jido Action that makes HTTP requests to external APIs using Tesla.
  
  Uses Tesla middleware for authentication, rate limiting, and retry logic.
  
  Input: State with loaded configuration and credentials
  Output: State with API response data
  """
  
  use Jido.Action,
    name: "make_api_request", 
    description: "Makes HTTP request to external API"

  require Logger

  @impl true
  def run(%{config: config, credentials: credentials} = state, _context) do
    Logger.info("MakeApiRequest: Starting API request")
    
    with {:ok, client} <- build_tesla_client(config, credentials),
         {:ok, request_params} <- build_request_params(config),
         {:ok, response} <- execute_request(client, request_params) do
      
      updated_state = Map.put(state, :last_response, response)
      Logger.info("MakeApiRequest: Successfully completed API request")
      {:ok, updated_state}
    else
      {:error, reason} = error ->
        Logger.error("MakeApiRequest failed: #{inspect(reason)}")
        error
    end
  end

  defp build_tesla_client(config, credentials) do
    %{integration: integration, bot_config: _bot_config} = config
    
    middleware = [
      # JSON handling
      Tesla.Middleware.JSON,
      
      # Custom authentication middleware
      {ApiBots.HttpClient.Middleware.ApiKeyAuth, 
       build_auth_options(integration.auth_strategy, credentials)},
      
      # Rate limiting middleware
      {ApiBots.HttpClient.Middleware.RateLimiter,
       integration_id: integration.id,
       rate_limit_info: integration.rate_limit_info || %{}},
      
      # Retry middleware with exponential backoff
      {ApiBots.HttpClient.Middleware.Retry,
       max_retries: 3,
       base_delay_ms: 1000,
       max_delay_ms: 30_000}
    ]
    
    client = Tesla.client(middleware, Tesla.Adapter.Finch)
    {:ok, client}
  rescue
    error -> {:error, "Failed to build Tesla client: #{inspect(error)}"}
  end

  defp build_auth_options(:api_key_header, credentials) do
    %{
      auth_strategy: :api_key_header,
      api_key: Map.get(credentials, "api_key", Map.get(credentials, :api_key)),
      header_name: Map.get(credentials, "header_name", Map.get(credentials, :header_name, "x-api-key"))
    }
  end

  defp build_auth_options(:bearer_token, credentials) do
    %{
      auth_strategy: :bearer_token,
      api_key: Map.get(credentials, "token", Map.get(credentials, :token))
    }
  end

  defp build_auth_options(:oauth2, credentials) do
    %{
      auth_strategy: :oauth2,
      credentials: credentials
    }
  end

  defp build_request_params(%{integration: integration, input_configuration: input_config}) do
    # Build the request based on input configuration
    method = Map.get(input_config, "method", Map.get(input_config, :method, "GET"))
    path = Map.get(input_config, "path", Map.get(input_config, :path, "/"))
    headers = Map.get(input_config, "headers", Map.get(input_config, :headers, %{}))
    query_params = Map.get(input_config, "query_params", Map.get(input_config, :query_params, %{}))
    body = Map.get(input_config, "body", Map.get(input_config, :body))
    
    url = build_url(integration.base_url, path)
    
    request_params = %{
      method: String.downcase(method),
      url: url,
      headers: headers,
      query: query_params
    }
    
    # Add body for POST/PUT/PATCH requests
    request_params = if body && method in ["POST", "PUT", "PATCH"] do
      Map.put(request_params, :body, body)
    else
      request_params
    end
    
    {:ok, request_params}
  rescue
    error -> {:error, "Failed to build request params: #{inspect(error)}"}
  end

  defp build_url(base_url, path) do
    base_url = String.trim_trailing(base_url, "/")
    path = if String.starts_with?(path, "/"), do: path, else: "/" <> path
    base_url <> path
  end

  defp execute_request(client, %{method: method, url: url} = params) do
    case method do
      "get" -> 
        Tesla.get(client, url, headers: Map.get(params, :headers, []), query: Map.get(params, :query, []))
      "post" -> 
        Tesla.post(client, url, Map.get(params, :body), headers: Map.get(params, :headers, []), query: Map.get(params, :query, []))
      "put" -> 
        Tesla.put(client, url, Map.get(params, :body), headers: Map.get(params, :headers, []), query: Map.get(params, :query, []))
      "patch" -> 
        Tesla.patch(client, url, Map.get(params, :body), headers: Map.get(params, :headers, []), query: Map.get(params, :query, []))
      "delete" -> 
        Tesla.delete(client, url, headers: Map.get(params, :headers, []), query: Map.get(params, :query, []))
      _ -> 
        {:error, "Unsupported HTTP method: #{method}"}
    end
  end
end