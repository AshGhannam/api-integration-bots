defmodule ApiBots.BotAgentSupervisor do
  @moduledoc """
  DynamicSupervisor for managing BotAgent processes.
  
  This supervisor is responsible for:
  - Starting new BotAgent processes on demand
  - Supervising running bot agents with :one_for_one strategy
  - Isolating failures so one bot crash doesn't affect others
  """
  
  use DynamicSupervisor
  require Logger
  
  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end
  
  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end
  
  @doc """
  Starts a new BotAgent for the given execution_log_id.
  
  Returns {:ok, pid} on success or {:error, reason} on failure.
  """
  def start_bot_agent(execution_log_id) when is_binary(execution_log_id) do
    Logger.info("Starting bot agent for execution_log_id: #{execution_log_id}")
    
    child_spec = {
      ApiBots.BotAgent,
      %{execution_log_id: execution_log_id}
    }
    
    case DynamicSupervisor.start_child(__MODULE__, child_spec) do
      {:ok, pid} = success ->
        Logger.info("Successfully started bot agent #{inspect(pid)} for execution_log_id: #{execution_log_id}")
        success
      {:error, reason} = error ->
        Logger.error("Failed to start bot agent for execution_log_id: #{execution_log_id}, reason: #{inspect(reason)}")
        error
    end
  end
  
  @doc """
  Returns the number of currently running bot agents.
  """
  def count_running_agents do
    DynamicSupervisor.count_children(__MODULE__)
  end
  
  @doc """
  Lists all currently running bot agent PIDs.
  """
  def list_running_agents do
    DynamicSupervisor.which_children(__MODULE__)
    |> Enum.map(fn {_, pid, _, _} -> pid end)
  end
end