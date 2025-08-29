defmodule ApiBotsWeb.PageController do
  use ApiBotsWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
