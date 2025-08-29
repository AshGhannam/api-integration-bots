defmodule ApiBotsWeb.ExecutionLogLive do
  @moduledoc """
  LiveView for monitoring bot execution logs.
  
  Provides a real-time dashboard for:
  - Viewing all execution logs across all bots
  - Filtering by bot, status, or date range
  - Real-time updates as executions complete
  - Detailed execution result inspection
  - Performance metrics and analytics
  """
  
  use ApiBotsWeb, :live_view
  
  alias ApiBots.Bots
  require Logger
  require Ash.Query

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      # Subscribe to bot events for real-time updates
      Phoenix.PubSub.subscribe(ApiBots.PubSub, "bot_events")
    end
    
    socket =
      socket
      |> assign(:page_title, "Execution Monitoring")
      |> assign(:filter_status, "all")
      |> assign(:filter_bot_id, "all")
      |> assign(:selected_log, nil)
      |> load_execution_logs()
      |> load_bots_for_filter()
      |> calculate_metrics()
    
    {:ok, socket}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :index, _params) do
    socket
    |> assign(:page_title, "Execution Monitoring")
    |> assign(:selected_log, nil)
  end

  defp apply_action(socket, :show, %{"id" => id}) do
    execution_log = Ash.get!(Bots.ExecutionLog, id, load: [:bot_configuration])
    
    socket
    |> assign(:page_title, "Execution Log Details")
    |> assign(:selected_log, execution_log)
  end

  @impl true
  def handle_event("filter_status", %{"status" => status}, socket) do
    socket =
      socket
      |> assign(:filter_status, status)
      |> load_execution_logs()
      |> calculate_metrics()
    
    {:noreply, socket}
  end

  def handle_event("filter_bot", %{"bot_id" => bot_id}, socket) do
    socket =
      socket
      |> assign(:filter_bot_id, bot_id)
      |> load_execution_logs()
      |> calculate_metrics()
    
    {:noreply, socket}
  end

  def handle_event("clear_filters", _params, socket) do
    socket =
      socket
      |> assign(:filter_status, "all")
      |> assign(:filter_bot_id, "all")
      |> load_execution_logs()
      |> calculate_metrics()
    
    {:noreply, socket}
  end

  def handle_event("retry_execution", %{"id" => id}, socket) do
    case Ash.get(Bots.ExecutionLog, id, load: [:bot_configuration]) do
      {:ok, execution_log} ->
        # Trigger a new execution of the same bot
        case Ash.update(execution_log.bot_configuration, :execute) do
          {:ok, _updated_bot} ->
            socket =
              socket
              |> put_flash(:info, "Bot execution retry initiated successfully")
              |> load_execution_logs()
            
            {:noreply, socket}
          
          {:error, error} ->
            Logger.error("Failed to retry bot execution: #{inspect(error)}")
            {:noreply, put_flash(socket, :error, "Failed to retry bot execution")}
        end
      
      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Execution log not found")}
    end
  end

  @impl true
  def handle_info({:bot_signal, signal}, socket) do
    Logger.info("ExecutionLogLive received signal: #{signal.type}")
    
    # Update logs when execution status changes
    socket = 
      case signal.type do
        type when type in ["bot.run.started", "bot.run.completed", "bot.run.failed", "bot.run.rate_limited"] ->
          socket
          |> load_execution_logs()
          |> calculate_metrics()
        _ ->
          socket
      end
    
    {:noreply, socket}
  end

  def handle_info(msg, socket) do
    Logger.debug("ExecutionLogLive received unknown message: #{inspect(msg)}")
    {:noreply, socket}
  end

  defp load_execution_logs(socket) do
    query = Bots.ExecutionLog
    
    query = if socket.assigns.filter_status != "all" do
      status_atom = String.to_atom(socket.assigns.filter_status)
      Ash.Query.filter(query, [status: status_atom])
    else
      query
    end
    
    query = if socket.assigns.filter_bot_id != "all" do
      Ash.Query.filter(query, [bot_configuration_id: socket.assigns.filter_bot_id])
    else
      query
    end
    
    execution_logs = 
      query
      |> Ash.read!(
        load: [:bot_configuration], 
        sort: [started_at: :desc],
        limit: 100
      )
    
    assign(socket, :execution_logs, execution_logs)
  end

  defp load_bots_for_filter(socket) do
    bots = Ash.read!(Bots.BotConfiguration, sort: [name: :asc])
    assign(socket, :bots_for_filter, bots)
  end


  defp calculate_metrics(socket) do
    logs = socket.assigns.execution_logs
    total_executions = length(logs)
    
    success_count = Enum.count(logs, &(&1.status == :success))
    failed_count = Enum.count(logs, &(&1.status == :failed))
    running_count = Enum.count(logs, &(&1.status == :running))
    rate_limited_count = Enum.count(logs, &(&1.status == :rate_limited))
    
    success_rate = if total_executions > 0, do: Float.round(success_count / total_executions * 100, 1), else: 0
    
    # Calculate average execution time for completed executions
    completed_logs = Enum.filter(logs, &(not is_nil(&1.completed_at)))
    avg_duration = if length(completed_logs) > 0 do
      durations = Enum.map(completed_logs, fn log ->
        DateTime.diff(log.completed_at, log.started_at, :millisecond)
      end)
      Float.round(Enum.sum(durations) / length(durations), 0)
    else
      0
    end
    
    metrics = %{
      total_executions: total_executions,
      success_count: success_count,
      failed_count: failed_count,
      running_count: running_count,
      rate_limited_count: rate_limited_count,
      success_rate: success_rate,
      avg_duration_ms: avg_duration
    }
    
    assign(socket, :metrics, metrics)
  end

  defp format_datetime(datetime) do
    case datetime do
      %DateTime{} = dt ->
        Calendar.strftime(dt, "%Y-%m-%d %H:%M:%S")
      _ ->
        "N/A"
    end
  end

  defp format_duration(started_at, completed_at) do
    case {started_at, completed_at} do
      {%DateTime{} = start, %DateTime{} = finish} ->
        diff = DateTime.diff(finish, start, :millisecond)
        if diff < 1000 do
          "#{diff}ms"
        else
          "#{Float.round(diff / 1000, 1)}s"
        end
      {%DateTime{}, nil} ->
        "Running..."
      _ ->
        "N/A"
    end
  end

  defp status_badge_class(status) do
    case status do
      :success -> "bg-green-100 text-green-800 ring-green-600/20"
      :failed -> "bg-red-100 text-red-800 ring-red-600/20"
      :running -> "bg-blue-100 text-blue-800 ring-blue-600/20"
      :rate_limited -> "bg-yellow-100 text-yellow-800 ring-yellow-600/20"
      _ -> "bg-gray-100 text-gray-800 ring-gray-500/10"
    end
  end

  defp format_json(data) when is_map(data) do
    Jason.encode!(data, pretty: true)
  end
  defp format_json(data) when is_binary(data) do
    case Jason.decode(data) do
      {:ok, parsed} -> Jason.encode!(parsed, pretty: true)
      {:error, _} -> data
    end
  end
  defp format_json(data), do: inspect(data, pretty: true)
end