defmodule ApiBots.BotAgent do
  @moduledoc """
  A Jido Agent that executes a single run of a configured bot.
  
  Each agent is spawned as an isolated, supervised process for one bot execution,
  ensuring fault tolerance and concurrent execution capability.
  """
  
  use Jido.Agent,
    name: "bot_agent",
    description: "Executes a single run of a configured bot",
    actions: [
      ApiBots.Actions.LoadConfiguration,
      ApiBots.Actions.MakeApiRequest,
      ApiBots.Actions.HandleApiResponse,
      ApiBots.Actions.UpdateExecutionStatus
    ]

  alias ApiBots.Bots
  require Logger

  @impl true
  def mount(%{execution_log_id: execution_log_id} = _args) do
    # Initialize agent state with execution log ID and FSM state
    state = %{
      execution_log_id: execution_log_id,
      fsm_state: :initializing,
      retry_count: 0,
      config: nil,
      credentials: nil,
      last_response: nil
    }

    Logger.info("Starting BotAgent for execution_log_id: #{execution_log_id}")
    
    # Update status to running and begin workflow
    case Ash.update(
      Ash.get!(Bots.ExecutionLog, execution_log_id),
      %{status: :running}
    ) do
      {:ok, _log} ->
        # Start the main workflow
        {:ok, state, {:continue, :run_workflow}}
      {:error, error} ->
        Logger.error("Failed to update execution log status: #{inspect(error)}")
        {:error, error}
    end
  end

  @impl true
  def handle_continue(:run_workflow, state) do
    Logger.info("Starting bot workflow for execution_log_id: #{state.execution_log_id}")
    
    # Execute the workflow using composable Jido actions
    result = run_bot_workflow(state)
    
    case result do
      {:ok, final_state} ->
        Logger.info("Bot workflow completed successfully")
        {:noreply, %{final_state | fsm_state: :completed}}
      {:error, reason} ->
        Logger.error("Bot workflow failed: #{inspect(reason)}")
        {:noreply, %{state | fsm_state: :failed}}
    end
  end

  defp run_bot_workflow(state) do
    with {:ok, config_state} <- execute_action(ApiBots.Actions.LoadConfiguration, state),
         {:ok, request_state} <- execute_action(ApiBots.Actions.MakeApiRequest, config_state),
         {:ok, response_state} <- execute_action(ApiBots.Actions.HandleApiResponse, request_state),
         {:ok, final_state} <- execute_action(ApiBots.Actions.UpdateExecutionStatus, response_state, %{status: :success}) do
      {:ok, final_state}
    else
      {:error, reason} = error ->
        # Update execution status to failed
        execute_action(ApiBots.Actions.UpdateExecutionStatus, state, %{error_reason: reason})
        error
    end
  end

  defp execute_action(action_module, state, extra_params \\ nil) do
    context = if extra_params, do: %{extra_params: extra_params}, else: %{}
    
    case action_module.run(state, context) do
      {:ok, updated_state} ->
        {:ok, updated_state}
      {:error, reason} = error ->
        Logger.error("Action #{action_module} failed: #{inspect(reason)}")
        error
    end
  end
end