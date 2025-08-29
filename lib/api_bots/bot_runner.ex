defmodule ApiBots.BotRunner do
  @moduledoc """
  Coordinates the starting of bot agents via the DynamicSupervisor.
  
  This module acts as the bridge between Ash actions and the Jido agent layer,
  maintaining the decoupling between the declarative core and autonomous logic.
  """
  
  require Logger
  
  @doc """
  Starts a new bot agent for the given execution_log_id.
  
  This function is called from Ash actions (like the :execute action on BotConfiguration)
  to dispatch bot runs to the autonomous agent layer.
  """
  def start_agent(execution_log_id) when is_binary(execution_log_id) do
    Logger.info("BotRunner dispatching agent for execution_log_id: #{execution_log_id}")
    
    case ApiBots.BotAgentSupervisor.start_bot_agent(execution_log_id) do
      {:ok, _pid} = success ->
        Logger.info("BotRunner successfully dispatched agent for execution_log_id: #{execution_log_id}")
        success
      {:error, reason} = error ->
        Logger.error("BotRunner failed to dispatch agent for execution_log_id: #{execution_log_id}, reason: #{inspect(reason)}")
        error
    end
  end
  
  @doc """
  Returns statistics about currently running bot agents.
  """
  def agent_stats do
    ApiBots.BotAgentSupervisor.count_running_agents()
  end
  
  @doc """
  Lists all currently running bot agents.
  """
  def list_agents do
    ApiBots.BotAgentSupervisor.list_running_agents()
  end
end