mix archive.install hex igniter_new

mix archive.install hex phx_new

mix igniter.new api_bots \
  --with phx.new \
  --install ash,ash_postgres,ash_phoenix,ash_authentication,ash_authentication_phoenix,ash_admin,ash_oban


mix igniter.install ash_authentication_phoenix --auth-strategy magic_link,password

mix ash_authentication.add_strategy password,magic_link

We are almost there! The following steps are missing:

    $ cd api_bots

    mix setup

Then configure your database in config/dev.exs and run:

    $ mix ecto.create

Start your Phoenix app with:

    $ mix phx.server



mix igniter.install usage_rules
mix usage_rules.sync CLAUDE.md --all \
  --inline usage_rules:all \
  --link-to-folder deps

