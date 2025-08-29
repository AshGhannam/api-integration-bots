defmodule ApiBotsWeb.BotLive do
  @moduledoc """
  LiveView for managing bot configurations.
  
  Provides a dashboard interface for:
  - Viewing all bot configurations
  - Creating new bots
  - Editing existing bots
  - Triggering manual bot executions
  - Viewing recent execution history
  """
  
  use ApiBotsWeb, :live_view
  
  alias ApiBots.Bots
  alias ApiBots.Integrations
  require Logger

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      # Subscribe to bot events for real-time updates
      Phoenix.PubSub.subscribe(ApiBots.PubSub, "bot_events")
    end
    
    socket =
      socket
      |> assign(:page_title, "Bot Management")
      |> assign(:form, nil)
      |> assign(:integrations, [])
      |> load_bots()
      |> load_integrations()
    
    {:ok, socket}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :index, _params) do
    socket
    |> assign(:page_title, "Bot Management")
    |> assign(:form, nil)
  end

  defp apply_action(socket, :new, _params) do
    socket
    |> assign(:page_title, "Create New Bot")
    |> assign_form()
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    bot_config = Ash.get!(Bots.BotConfiguration, id, load: [:integration])
    
    socket
    |> assign(:page_title, "Edit Bot: #{bot_config.name}")
    |> assign(:bot_config, bot_config)
    |> assign_form(bot_config)
  end

  defp apply_action(socket, :show, %{"id" => id}) do
    bot_config = Ash.get!(Bots.BotConfiguration, id, load: [:integration, :execution_logs])
    
    socket
    |> assign(:page_title, "Bot: #{bot_config.name}")
    |> assign(:bot_config, bot_config)
    |> assign(:form, nil)
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    case Ash.get(Bots.BotConfiguration, id) do
      {:ok, bot_config} ->
        case Ash.destroy(bot_config) do
          :ok ->
            socket =
              socket
              |> put_flash(:info, "Bot deleted successfully")
              |> load_bots()
            
            {:noreply, socket}
          
          {:error, error} ->
            Logger.error("Failed to delete bot: #{inspect(error)}")
            {:noreply, put_flash(socket, :error, "Failed to delete bot")}
        end
      
      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Bot not found")}
    end
  end

  def handle_event("execute_bot", %{"id" => id}, socket) do
    case Ash.get(Bots.BotConfiguration, id) do
      {:ok, bot_config} ->
        case Ash.update(bot_config, :execute) do
          {:ok, _updated_bot} ->
            socket =
              socket
              |> put_flash(:info, "Bot execution initiated successfully")
              |> load_bots()
            
            {:noreply, socket}
          
          {:error, error} ->
            Logger.error("Failed to execute bot: #{inspect(error)}")
            {:noreply, put_flash(socket, :error, "Failed to execute bot")}
        end
      
      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Bot not found")}
    end
  end

  def handle_event("validate", %{"bot_configuration" => bot_params}, socket) do
    changeset = 
      if Map.has_key?(socket.assigns, :bot_config) do
        Ash.Changeset.for_update(socket.assigns.bot_config, :update, bot_params)
      else
        Ash.Changeset.for_create(Bots.BotConfiguration, :create, bot_params)
      end
      |> Map.put(:action, :validate)
    
    {:noreply, assign_form(socket, changeset)}
  end

  def handle_event("save", %{"bot_configuration" => bot_params}, socket) do
    save_bot(socket, socket.assigns.live_action, bot_params)
  end

  defp save_bot(socket, :new, bot_params) do
    case Ash.create(Bots.BotConfiguration, :create, bot_params) do
      {:ok, _bot_config} ->
        socket =
          socket
          |> put_flash(:info, "Bot created successfully")
          |> push_navigate(to: ~p"/bots")

        {:noreply, socket}

      {:error, changeset} ->
        {:noreply, assign_form(socket, changeset)}
    end
  end

  defp save_bot(socket, :edit, bot_params) do
    case Ash.update(socket.assigns.bot_config, :update, bot_params) do
      {:ok, _bot_config} ->
        socket =
          socket
          |> put_flash(:info, "Bot updated successfully")
          |> push_navigate(to: ~p"/bots")

        {:noreply, socket}

      {:error, changeset} ->
        {:noreply, assign_form(socket, changeset)}
    end
  end

  @impl true
  def handle_info({:bot_signal, signal}, socket) do
    Logger.info("BotLive received signal: #{signal.type}")
    
    # Update bots list when execution status changes
    socket = 
      case signal.type do
        type when type in ["bot.run.started", "bot.run.completed", "bot.run.failed"] ->
          load_bots(socket)
        _ ->
          socket
      end
    
    {:noreply, socket}
  end

  def handle_info(msg, socket) do
    Logger.debug("BotLive received unknown message: #{inspect(msg)}")
    {:noreply, socket}
  end

  defp assign_form(socket, changeset \\ nil) do
    changeset = changeset || 
      if Map.has_key?(socket.assigns, :bot_config) do
        Ash.Changeset.for_update(socket.assigns.bot_config, :update)
      else
        Ash.Changeset.for_create(Bots.BotConfiguration, :create)
      end

    assign(socket, :form, to_form(changeset, as: :bot_configuration))
  end

  defp load_bots(socket) do
    bots = Ash.read!(Bots.BotConfiguration, load: [:integration, :execution_logs])
    assign(socket, :bots, bots)
  end

  defp load_integrations(socket) do
    integrations = Ash.read!(Integrations.Integration)
    assign(socket, :integrations, integrations)
  end

  defp format_datetime(datetime) do
    case datetime do
      %DateTime{} = dt ->
        Calendar.strftime(dt, "%Y-%m-%d %H:%M:%S")
      _ ->
        "N/A"
    end
  end

  defp get_last_execution_status(bot_config) do
    case List.first(bot_config.execution_logs || []) do
      nil -> "Never run"
      log -> Atom.to_string(log.status)
    end
  end

  defp get_last_execution_time(bot_config) do
    case List.first(bot_config.execution_logs || []) do
      nil -> nil
      log -> log.started_at
    end
  end

  defp status_badge_class(status) do
    case status do
      "success" -> "bg-green-100 text-green-800"
      "failed" -> "bg-red-100 text-red-800"
      "running" -> "bg-blue-100 text-blue-800"
      "rate_limited" -> "bg-yellow-100 text-yellow-800"
      _ -> "bg-gray-100 text-gray-800"
    end
  end
end