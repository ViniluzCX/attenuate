defmodule Attenuate.StrictInteger do
  @moduledoc """
  An integer that is only cast from an integer. Ecto's `:integer` also accepts
  text such as `"1798600000"`.
  """

  use Ecto.Type

  @impl true
  def type, do: :integer

  @impl true
  def cast(value) when is_integer(value), do: {:ok, value}
  def cast(_value), do: :error

  @impl true
  def load(value), do: cast(value)

  @impl true
  def dump(value), do: cast(value)
end
