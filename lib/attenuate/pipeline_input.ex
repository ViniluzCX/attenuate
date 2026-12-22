defmodule Attenuate.PipelineInput do
  @moduledoc """
  The common setup of the `Input` of an operation: an embedded schema cast from
  the params of a request. The module that uses it defines `changeset/1`, where
  every rule lives.
  """

  defmacro __using__(_options) do
    quote do
      use Ecto.Schema

      import Ecto.Changeset

      @primary_key false

      @doc "The params as a typed struct."
      def cast_params(params), do: Attenuate.PipelineInput.cast_params(__MODULE__, params)
    end
  end

  @doc """
  Casts `params` with `input.changeset/1`. Anything but a map with string keys is
  `:invalid_params` and never reaches Ecto, which would accept atom keys and
  raise on mixed ones.
  """
  @spec cast_params(module(), term()) ::
          {:ok, struct()} | {:error, Ecto.Changeset.t() | :invalid_params}
  def cast_params(input, params) do
    case string_keyed_map?(params) do
      true -> params |> input.changeset() |> Ecto.Changeset.apply_action(:insert)
      false -> {:error, :invalid_params}
    end
  end

  defp string_keyed_map?(%{} = params), do: params |> Map.keys() |> Enum.all?(&is_binary/1)
  defp string_keyed_map?(_params), do: false
end
