# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs
#
# Inside the script, you can read and write to any of your
# repositories directly:
#
#     ApiBots.Repo.insert!(%ApiBots.SomeSchema{})
#
# We recommend using the bang functions (`insert!`, `update!`
# and so on) as they will fail if something goes wrong.

alias ApiBots.{Integrations, Bots}
require Logger

Logger.info("🌱 Seeding API Integration Bot Platform...")

# Clear existing data (development only)
if Mix.env() == :dev do
  Logger.info("Clearing existing seed data...")
  
  # Get all records and destroy them
  try do
    Ash.read!(Bots.ExecutionLog) |> Enum.each(&Ash.destroy!/1)
  rescue
    _ -> :ok
  end
  
  try do
    Ash.read!(Bots.BotConfiguration) |> Enum.each(&Ash.destroy!/1)
  rescue
    _ -> :ok
  end
  
  try do
    Ash.read!(Integrations.Credential) |> Enum.each(&Ash.destroy!/1)
  rescue
    _ -> :ok
  end
  
  try do
    Ash.read!(Integrations.Integration) |> Enum.each(&Ash.destroy!/1)
  rescue
    _ -> :ok
  end
end

# Sample Integrations
Logger.info("Creating sample integrations...")

jsonplaceholder = Ash.create!(Integrations.Integration, %{
  name: "JSONPlaceholder API",
  base_url: "https://jsonplaceholder.typicode.com",
  auth_strategy: :api_key_header,
  rate_limit_info: %{
    "requests_per_minute" => 100,
    "burst_limit" => 10
  }
})

httpbin = Ash.create!(Integrations.Integration, %{
  name: "HTTPBin",
  base_url: "https://httpbin.org", 
  auth_strategy: :bearer_token,
  rate_limit_info: %{
    "requests_per_minute" => 60,
    "burst_limit" => 5
  }
})

# Sample Credentials
Logger.info("Creating sample credentials...")

jsonplaceholder_cred = Ash.create!(Integrations.Credential, %{
  integration_id: jsonplaceholder.id,
  name: "JSONPlaceholder Demo Key",
  credentials: %{
    api_key: "demo-api-key-12345",
    description: "Demo API key for JSONPlaceholder (no auth required)"
  }
})

httpbin_cred = Ash.create!(Integrations.Credential, %{
  integration_id: httpbin.id,
  name: "HTTPBin Test Token", 
  credentials: %{
    api_key: "Bearer test-token-67890",
    description: "Test bearer token for HTTPBin"
  }
})

# Sample Bot Configurations
Logger.info("Creating sample bot configurations...")

# Bot 1: Get Posts from JSONPlaceholder
posts_bot = Ash.create!(Bots.BotConfiguration, %{
  name: "Fetch Latest Posts",
  description: "Fetches the latest posts from JSONPlaceholder API every 5 minutes",
  integration_id: jsonplaceholder.id,
  credential_id: jsonplaceholder_cred.id,
  enabled: true,
  endpoint_path: "/posts",
  http_method: "GET",
  headers: %{
    "Accept" => "application/json",
    "User-Agent" => "ApiBots/1.0"
  },
  schedule_expression: "*/5 * * * *"  # Every 5 minutes
})

# Bot 2: Create Test Post
create_post_bot = Ash.create!(Bots.BotConfiguration, %{
  name: "Create Test Post",
  description: "Creates a test post via JSONPlaceholder API",
  integration_id: jsonplaceholder.id,
  credential_id: jsonplaceholder_cred.id,
  enabled: true,
  endpoint_path: "/posts",
  http_method: "POST",
  request_body: Jason.encode!(%{
    title: "Test Post from ApiBots",
    body: "This is a test post created by the API Integration Bot Platform",
    userId: 1
  }),
  headers: %{
    "Content-Type" => "application/json",
    "Accept" => "application/json"
  }
})

# Bot 3: HTTPBin IP Check
ip_check_bot = Ash.create!(Bots.BotConfiguration, %{
  name: "Check External IP", 
  description: "Checks external IP address using HTTPBin service",
  integration_id: httpbin.id,
  credential_id: httpbin_cred.id,
  enabled: true,
  endpoint_path: "/ip",
  http_method: "GET",
  headers: %{
    "Accept" => "application/json"
  },
  schedule_expression: "0 */1 * * *"  # Every hour
})

# Bot 4: HTTPBin Echo Test
echo_bot = Ash.create!(Bots.BotConfiguration, %{
  name: "Echo Test Bot",
  description: "Tests HTTPBin echo endpoint with custom data",
  integration_id: httpbin.id,
  credential_id: httpbin_cred.id,
  enabled: false,  # Disabled by default
  endpoint_path: "/post",
  http_method: "POST",
  request_body: Jason.encode!(%{
    message: "Hello from ApiBots Platform!",
    timestamp: DateTime.utc_now() |> DateTime.to_iso8601(),
    platform: "Elixir/Phoenix/Ash/Jido"
  }),
  headers: %{
    "Content-Type" => "application/json",
    "Accept" => "application/json"
  }
})

Logger.info("✅ Sample data created successfully!")

Logger.info("""

🎉 API Integration Bot Platform seeded with:

📡 INTEGRATIONS:
  • JSONPlaceholder API (#{jsonplaceholder.id})
  • HTTPBin Service (#{httpbin.id})

🔐 CREDENTIALS:
  • JSONPlaceholder Demo Key (#{jsonplaceholder_cred.id})
  • HTTPBin Test Token (#{httpbin_cred.id})

🤖 BOT CONFIGURATIONS:
  • Fetch Latest Posts (#{posts_bot.id}) - ✅ ENABLED, runs every 5 min
  • Create Test Post (#{create_post_bot.id}) - ✅ ENABLED, manual trigger
  • Check External IP (#{ip_check_bot.id}) - ✅ ENABLED, runs hourly  
  • Echo Test Bot (#{echo_bot.id}) - ⏸️  DISABLED, manual trigger

🚀 Ready to test! Visit:
  • Bot Management: http://localhost:4000/bots
  • Execution Monitoring: http://localhost:4000/executions
  • Webhook Trigger: POST http://localhost:4000/webhooks/bots/:bot_id

💡 Try triggering a bot manually via the web interface!
""")
