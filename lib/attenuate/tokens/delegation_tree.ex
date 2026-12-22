defmodule Attenuate.Tokens.DelegationTree do
  @moduledoc """
  A root token and the links observed below it, each after its parent. The first
  node is the root. `truncated?` when there were more links than are shown.
  """

  alias Attenuate.Tokens.DelegationNode

  @type t :: %__MODULE__{nodes: [DelegationNode.t()], truncated?: boolean()}

  defstruct nodes: [], truncated?: false
end
