defmodule ApiBots.Repo.Migrations.ExtendBotConfigurationForApiExecution do
  use Ecto.Migration

  def change do
    alter table(:bot_configurations) do
      # Remove old fields that are no longer needed
      remove :task_module
      remove :input_configuration
      
      # Add new API-specific fields
      add :description, :text
      add :endpoint_path, :text, null: false
      add :http_method, :text, null: false, default: "GET"
      add :request_body, :text
      add :headers, :map, default: %{}
      add :schedule_expression, :text
    end
  end
end
