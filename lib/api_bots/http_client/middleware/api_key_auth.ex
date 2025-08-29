defmodule ApiBots.HttpClient.Middleware.ApiKeyAuth do
  @moduledoc """
  Tesla middleware for API key authentication.
  
  Supports different API key authentication strategies as defined in Integration resources:
  - :api_key_header - Adds API key to specified header
  - :bearer_token - Adds Bearer token to Authorization header
  """
  
  @behaviour Tesla.Middleware
  
  def call(env, next, options) do
    env
    |> add_auth_header(options)
    |> Tesla.run(next)
  end
  
  defp add_auth_header(env, %{auth_strategy: :api_key_header, api_key: api_key, header_name: header_name}) do
    Tesla.put_header(env, header_name, api_key)
  end
  
  defp add_auth_header(env, %{auth_strategy: :bearer_token, api_key: api_key}) do
    Tesla.put_header(env, "authorization", "Bearer #{api_key}")
  end
  
  defp add_auth_header(env, %{auth_strategy: :oauth2}) do
    # OAuth2 would require more complex flow - placeholder for now
    # In production, this would handle OAuth2 token refresh, etc.
    env
  end
  
  defp add_auth_header(env, _options) do
    # No authentication or unsupported strategy
    env
  end
end