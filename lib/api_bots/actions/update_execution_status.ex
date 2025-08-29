defmodule ApiBots.Actions.UpdateExecutionStatus do
  @moduledoc """
  Jido Action that updates the ExecutionLog status in the database.
  
  This action persists the final result of bot execution back to the Ash core,
  maintaining the audit trail and allowing the system to track bot performance.
  
  Input: State with execution results
  Output: Updated state with final status persisted
  """
  
  use Jido.Action,
    name: "update_execution_status",
    description: "Updates execution log with final status and results"

  alias ApiBots.Bots
  require Logger

  @impl true
  def run(%{execution_log_id: execution_log_id} = state, context) do
    # Determine status and details from state or context
    {status, result_data, error_data} = extract_status_from_state(state, context)
    
    Logger.info("UpdateExecutionStatus: Updating execution_log_id #{execution_log_id} to status: #{status}")
    
    case update_execution_log(execution_log_id, status, result_data, error_data) do
      {:ok, updated_log} ->
        Logger.info("UpdateExecutionStatus: Successfully updated execution log")
        {:ok, Map.put(state, :execution_log, updated_log)}
        
      {:error, reason} = error ->
        Logger.error("UpdateExecutionStatus failed: #{inspect(reason)}")
        error
    end
  end

  defp extract_status_from_state(state, context) do
    # Check if this is being called with explicit status from context or error handling
    cond do
      # Explicit success status passed via context
      Map.get(context, :status) == :success ->
        result_data = build_success_result(state)
        {:success, result_data, nil}
        
      # Explicit failure with reason passed via context  
      Map.has_key?(context, :error_reason) ->
        error_data = build_error_details(Map.get(context, :error_reason), state)
        {:failed, nil, error_data}
        
      # Check state for error indicators
      Map.has_key?(state, :error_details) ->
        error_data = build_error_details(state.error_details, state)
        {:failed, nil, error_data}
        
      # Check for successful parsed response
      Map.has_key?(state, :parsed_response) && Map.get(state.parsed_response, :success, false) ->
        result_data = build_success_result(state)
        {:success, result_data, nil}
        
      # Default to success if we have a response
      Map.has_key?(state, :last_response) ->
        result_data = build_success_result(state)
        {:success, result_data, nil}
        
      # No clear indicators, default to failed
      true ->
        error_data = %{
          type: :unknown_error,
          message: "Bot execution completed without clear success or error indicators"
        }
        {:failed, nil, error_data}
    end
  end

  defp build_success_result(state) do
    result = %{
      completed_at: DateTime.utc_now(),
      execution_duration_ms: calculate_execution_duration(state)
    }
    
    # Add parsed response data if available
    result = if Map.has_key?(state, :parsed_response) do
      Map.put(result, :api_response, state.parsed_response)
    else
      result
    end
    
    # Add raw response metadata if available
    result = if Map.has_key?(state, :last_response) do
      response_metadata = %{
        status_code: state.last_response.status,
        headers_count: length(state.last_response.headers),
        response_size_bytes: byte_size(inspect(state.last_response.body))
      }
      Map.put(result, :response_metadata, response_metadata)
    else
      result
    end
    
    result
  end

  defp build_error_details(error_reason, state) do
    base_error = %{
      failed_at: DateTime.utc_now(),
      execution_duration_ms: calculate_execution_duration(state)
    }
    
    # Add error reason details
    error_details = case error_reason do
      %{} = error_map ->
        Map.merge(base_error, error_map)
        
      binary when is_binary(binary) ->
        Map.put(base_error, :error_message, binary)
        
      other ->
        Map.put(base_error, :error_details, inspect(other))
    end
    
    # Add response context if available for debugging
    if Map.has_key?(state, :last_response) do
      response_context = %{
        attempted_url: state.last_response.url,
        response_status: state.last_response.status,
        response_headers: state.last_response.headers
      }
      Map.put(error_details, :response_context, response_context)
    else
      error_details
    end
  end

  defp calculate_execution_duration(%{execution_log_id: _} = _state) do
    # In a real implementation, we would calculate from the started_at timestamp
    # For now, return a placeholder - could be enhanced by storing start time in agent state
    0
  end

  defp update_execution_log(execution_log_id, status, result_data, error_data) do
    case Ash.get(Bots.ExecutionLog, execution_log_id) do
      {:ok, execution_log} ->
        update_params = %{
          status: status,
          completed_at: DateTime.utc_now()
        }
        
        # Add result or error data based on status
        update_params = cond do
          status == :success && result_data ->
            Map.put(update_params, :result, result_data)
            
          status == :failed && error_data ->
            Map.put(update_params, :error_details, error_data)
            
          true ->
            update_params
        end
        
        Ash.update(execution_log, update_params)
        
      {:error, _} = error ->
        error
        
      nil ->
        {:error, "Execution log not found: #{execution_log_id}"}
    end
  rescue
    error -> {:error, "Failed to update execution log: #{inspect(error)}"}
  end
end