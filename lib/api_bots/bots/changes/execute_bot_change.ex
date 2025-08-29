defmodule ApiBots.Bots.Changes.ExecuteBotChange do
  @moduledoc """
  Change module for the execute action on BotConfiguration.
  
  This change:
  1. Validates that the bot is enabled
  2. Creates an ExecutionLog record
  3. Starts a bot agent to handle the execution
  """
  
  use Ash.Resource.Change
  require Logger

  @impl true
  def change(changeset, _opts, _context) do
    bot_config = changeset.data
    
    # 1. Validate that the bot is enabled before proceeding
    if bot_config.enabled do
      # 2. Create a related ExecutionLog
      log_changeset = 
        Ash.Changeset.for_create(
          ApiBots.Bots.ExecutionLog, 
          :create,
          %{
            status: :pending, 
            started_at: DateTime.utc_now(),
            bot_configuration_id: bot_config.id
          }
        )
      
      case Ash.create(log_changeset) do
        {:ok, execution_log} ->
          # 3. After successful log creation, dispatch to bot runner
          case ApiBots.BotRunner.start_agent(execution_log.id) do
            {:ok, _pid} -> 
              Logger.info("Bot agent started for execution_log_id: #{execution_log.id}")
              :ok
            {:error, reason} -> 
              # Log the error but don't fail the changeset since the execution_log was created
              Logger.error("Failed to start bot agent: #{inspect(reason)}")
          end
          
          # Return the original changeset unchanged since this is an update action
          # but we don't need to update the bot configuration itself
          changeset
          
        {:error, error} ->
          Ash.Changeset.add_error(changeset, error)
      end
    else
      Ash.Changeset.add_error(changeset, field: :enabled, message: "cannot execute a disabled bot")
    end
  end
end