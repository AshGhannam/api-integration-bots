defmodule ApiBots.Actions.LoadConfiguration do
  @moduledoc """
  Jido Action that loads bot configuration, integration details, and credentials
  for a bot execution.
  
  Input: execution_log_id
  Output: Updated state with configuration data loaded
  """
  
  use Jido.Action,
    name: "load_configuration",
    description: "Loads bot configuration and credentials for execution"

  alias ApiBots.Bots
  require Logger

  @impl true
  def run(%{execution_log_id: execution_log_id} = state, _context) do
    Logger.info("LoadConfiguration: Loading config for execution_log_id: #{execution_log_id}")
    
    with {:ok, execution_log} <- fetch_execution_log(execution_log_id),
         {:ok, bot_config} <- fetch_bot_configuration(execution_log),
         {:ok, integration} <- fetch_integration(bot_config),
         {:ok, credential} <- fetch_credential(bot_config) do
      
      updated_state = %{
        state | 
        config: %{
          bot_config: bot_config,
          integration: integration,
          input_configuration: bot_config.input_configuration,
          task_module: bot_config.task_module
        },
        credentials: credential.credentials
      }
      
      Logger.info("LoadConfiguration: Successfully loaded configuration")
      {:ok, updated_state}
    else
      {:error, reason} = error ->
        Logger.error("LoadConfiguration failed: #{inspect(reason)}")
        error
    end
  end

  defp fetch_execution_log(execution_log_id) do
    case Ash.get(Bots.ExecutionLog, execution_log_id) do
      {:ok, log} -> {:ok, log}
      {:error, _} -> {:error, "Execution log not found"}
      nil -> {:error, "Execution log not found"}
    end
  end

  defp fetch_bot_configuration(execution_log) do
    case Ash.load(execution_log, :bot_configuration) do
      {:ok, loaded_log} when not is_nil(loaded_log.bot_configuration) -> 
        {:ok, loaded_log.bot_configuration}
      {:ok, _} -> 
        {:error, "Bot configuration not found"}
      {:error, reason} -> 
        {:error, "Failed to load bot configuration: #{inspect(reason)}"}
    end
  end

  defp fetch_integration(bot_config) do
    case Ash.load(bot_config, :integration) do
      {:ok, loaded_config} when not is_nil(loaded_config.integration) -> 
        {:ok, loaded_config.integration}
      {:ok, _} -> 
        {:error, "Integration not found"}
      {:error, reason} -> 
        {:error, "Failed to load integration: #{inspect(reason)}"}
    end
  end

  defp fetch_credential(bot_config) do
    case Ash.load(bot_config, :credential) do
      {:ok, loaded_config} when not is_nil(loaded_config.credential) -> 
        {:ok, loaded_config.credential}
      {:ok, _} -> 
        {:error, "Credential not found"}
      {:error, reason} -> 
        {:error, "Failed to load credential: #{inspect(reason)}"}
    end
  end
end