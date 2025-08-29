defmodule ApiBots.Bots.BotConfiguration do
  use Ash.Resource,
    otp_app: :api_bots,
    domain: ApiBots.Bots,
    data_layer: AshPostgres.DataLayer,
    extensions: [AshOban]

  postgres do
    table "bot_configurations"
    repo ApiBots.Repo
  end

  oban do
    triggers do
      trigger :schedule_execution do
        action :execute
        where expr(enabled == true and not is_nil(schedule_expression))
        read_action :schedulable_bots
        scheduler_cron "0 */5 * * *"
        queue :scheduled_bots
        max_attempts 3
      end
    end
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, allow_nil?: false, public?: true
    attribute :description, :string, public?: true
    attribute :enabled, :boolean, default: false, allow_nil?: false, public?: true
    
    # API Configuration
    attribute :endpoint_path, :string, allow_nil?: false, public?: true
    attribute :http_method, :string, default: "GET", allow_nil?: false, public?: true
    attribute :request_body, :string, public?: true
    attribute :headers, :map, default: %{}, public?: true
    
    # Scheduling
    attribute :schedule_expression, :string, public?: true
    
    timestamps()
  end

  relationships do
    belongs_to :integration, ApiBots.Integrations.Integration, public?: true
    belongs_to :credential, ApiBots.Integrations.Credential, public?: true
    has_many :execution_logs, ApiBots.Bots.ExecutionLog, public?: true
  end

  actions do
    defaults [:read, :update, :destroy]
    
    create :create do
      accept [
        :name, :description, :enabled, :endpoint_path, :http_method, 
        :request_body, :headers, :schedule_expression, :integration_id, :credential_id
      ]
      primary? true
    end
    
    read :schedulable_bots do
      description "Returns bots that have scheduling enabled"
      filter expr(enabled == true and not is_nil(schedule_expression))
      pagination keyset?: true, required?: false
    end
    
    update :execute do
      argument :runtime_params, :map, default: %{}
    end
  end
end
