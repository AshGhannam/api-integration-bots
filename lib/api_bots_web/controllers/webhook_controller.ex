defmodule ApiBotsWeb.WebhookController do
  @moduledoc """
  Controller for handling incoming webhooks from external services.
  
  This controller acts as a thin wrapper that:
  1. Authenticates/verifies incoming webhook requests
  2. Translates webhook payload into bot execution parameters
  3. Delegates to Ash actions for bot execution
  """
  
  use ApiBotsWeb, :controller
  
  alias ApiBots.Bots
  require Logger
  
  @doc """
  Processes incoming webhook events and triggers bot execution.
  
  Expected URL pattern: /webhooks/bots/:bot_id
  """
  def trigger_bot(conn, %{"bot_id" => bot_id} = params) do
    Logger.info("Webhook received for bot_id: #{bot_id}")
    
    with {:ok, bot_config} <- fetch_bot_configuration(bot_id),
         :ok <- verify_webhook_signature(conn, bot_config),
         {:ok, runtime_params} <- extract_runtime_params(params),
         {:ok, _execution_result} <- execute_bot(bot_config, runtime_params) do
      
      Logger.info("Webhook successfully triggered bot execution for bot_id: #{bot_id}")
      
      conn
      |> put_status(:accepted)
      |> json(%{
        status: "accepted",
        message: "Bot execution initiated",
        bot_id: bot_id
      })
    else
      {:error, :bot_not_found} ->
        Logger.warning("Webhook failed: Bot not found for bot_id: #{bot_id}")
        
        conn
        |> put_status(:not_found)
        |> json(%{
          error: "bot_not_found",
          message: "Bot configuration not found",
          bot_id: bot_id
        })
        
      {:error, :bot_disabled} ->
        Logger.warning("Webhook failed: Bot disabled for bot_id: #{bot_id}")
        
        conn
        |> put_status(:forbidden)
        |> json(%{
          error: "bot_disabled", 
          message: "Bot is currently disabled",
          bot_id: bot_id
        })
        
      {:error, :invalid_signature} ->
        Logger.warning("Webhook failed: Invalid signature for bot_id: #{bot_id}")
        
        conn
        |> put_status(:unauthorized)
        |> json(%{
          error: "invalid_signature",
          message: "Webhook signature verification failed"
        })
        
      {:error, reason} ->
        Logger.error("Webhook failed: #{inspect(reason)}")
        
        conn
        |> put_status(:internal_server_error)
        |> json(%{
          error: "execution_failed",
          message: "Failed to execute bot",
          details: inspect(reason)
        })
    end
  end

  @doc """
  Generic webhook endpoint that can route to different bots based on headers or payload.
  
  URL pattern: /webhooks/events
  """
  def handle_event(conn, params) do
    Logger.info("Generic webhook event received")
    
    with {:ok, bot_config} <- determine_target_bot(conn, params),
         :ok <- verify_webhook_signature(conn, bot_config),
         {:ok, runtime_params} <- extract_runtime_params(params),
         {:ok, _execution_result} <- execute_bot(bot_config, runtime_params) do
      
      Logger.info("Generic webhook successfully triggered bot execution")
      
      conn
      |> put_status(:accepted)  
      |> json(%{
        status: "accepted",
        message: "Event processed successfully"
      })
    else
      {:error, :no_matching_bot} ->
        Logger.warning("Generic webhook: No matching bot found")
        
        conn
        |> put_status(:not_found)
        |> json(%{
          error: "no_matching_bot",
          message: "No bot configured to handle this webhook"
        })
        
      error ->
        # Reuse error handling from trigger_bot
        handle_webhook_error(conn, error)
    end
  end

  defp fetch_bot_configuration(bot_id) do
    case Ash.get(Bots.BotConfiguration, bot_id) do
      {:ok, bot_config} when not is_nil(bot_config) ->
        if bot_config.enabled do
          {:ok, bot_config}
        else
          {:error, :bot_disabled}
        end
      {:ok, nil} ->
        {:error, :bot_not_found}
      {:error, _} ->
        {:error, :bot_not_found}
    end
  end

  defp determine_target_bot(conn, params) do
    # Strategy 1: Check for bot_id in headers
    case get_req_header(conn, "x-bot-id") do
      [bot_id] when is_binary(bot_id) ->
        fetch_bot_configuration(bot_id)
      _ ->
        # Strategy 2: Check for bot_id in payload
        case Map.get(params, "bot_id") do
          bot_id when is_binary(bot_id) ->
            fetch_bot_configuration(bot_id)
          _ ->
            # Strategy 3: Could implement routing based on webhook source
            # For now, return no matching bot
            {:error, :no_matching_bot}
        end
    end
  end

  defp verify_webhook_signature(conn, bot_config) do
    # Implementation would depend on the webhook signature scheme
    # Common patterns:
    # - HMAC-SHA256 with secret key
    # - JWT tokens
    # - API key verification
    
    # For now, implement a simple API key check
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token] ->
        # In production, this would validate against the bot's webhook secret
        # stored in the credential or bot configuration
        if valid_webhook_token?(token, bot_config) do
          :ok
        else
          {:error, :invalid_signature}
        end
      _ ->
        # For development, allow requests without signature
        # In production, you'd return {:error, :invalid_signature}
        Logger.warning("Webhook received without authorization header - allowing for development")
        :ok
    end
  end

  defp valid_webhook_token?(_token, _bot_config) do
    # Placeholder for actual token validation logic
    # This would typically:
    # 1. Load webhook secret from bot configuration or credentials
    # 2. Verify HMAC signature or JWT token
    # 3. Check token expiration if applicable
    true
  end

  defp extract_runtime_params(params) do
    # Extract relevant parameters from the webhook payload
    # Filter out controller-specific params
    runtime_params = 
      params
      |> Map.drop(["bot_id", "_format"])
      |> Map.put("webhook_timestamp", DateTime.utc_now())
      |> Map.put("webhook_source", "external")
    
    {:ok, runtime_params}
  end

  defp execute_bot(bot_config, runtime_params) do
    # Delegate to Ash action for bot execution
    case Ash.update(bot_config, :execute, %{runtime_params: runtime_params}) do
      {:ok, updated_config} ->
        {:ok, updated_config}
      {:error, changeset} ->
        {:error, changeset}
    end
  end

  defp handle_webhook_error(conn, {:error, :invalid_signature}) do
    conn
    |> put_status(:unauthorized)
    |> json(%{
      error: "invalid_signature",
      message: "Webhook signature verification failed"
    })
  end

  defp handle_webhook_error(conn, {:error, reason}) do
    conn
    |> put_status(:internal_server_error)  
    |> json(%{
      error: "processing_failed",
      message: "Failed to process webhook",
      details: inspect(reason)
    })
  end
end