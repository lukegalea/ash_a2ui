# Records a surface with what each source says of a value, for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_claims.exs
#
# (run against a fresh test build: the fixture resources live in private ETS, so
# every record is made in this one process). AshA2ui.Test.ContestedLeasesUI: a
# table and a :detail card, in both catalogs, for a reader who may not read one of
# the claims.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Test.{ContestedLease, ContestedLeasesUI, LeaseClaim}

[lease | _] =
  for {values, claims} <- [
        {%{
           name: "Harbour lease",
           rent: 1200,
           rent_evidence: "conflicting",
           rent_disagreement: 0.6,
           tenant: "Harbour Ltd",
           tenant_mark: "admitted"
         },
         [
           %{amount: 1200, source: "Rent roll", said_at: ~U[2026-11-03 09:00:00Z]},
           %{amount: "1250.50", source: "Signed lease", said_at: ~U[2026-01-15 14:30:00Z]},
           %{amount: 7777, source: "Private letter", restricted: true}
         ]},
        {%{
           name: "Elm Court",
           rent: 900,
           rent_evidence: "established",
           rent_disagreement: 0.0,
           tenant: "Elm",
           tenant_mark: "conflicting",
           tenant_claims: [
             %{"value" => "Elm Ltd", "source" => "Register", "at" => "2026-01-15"},
             %{"value" => "Elm and Sons", "source" => "Invoice"}
           ]
         }, []}
      ] do
    lease = Recording.create!(ContestedLease, values)

    for {claim, position} <- Enum.with_index(claims) do
      claim = Map.merge(claim, %{lease_id: lease.id, position: position})
      Recording.create!(LeaseClaim, claim)
    end

    lease
  end

for catalog <- [:admin_v1, :basic] do
  opts = [actor: %{role: :reader}, catalog: catalog]
  state = AshA2ui.Info.context_state_for(ContestedLeasesUI, %{"lease" => lease.id}, opts)
  messages = AshA2ui.Info.build_surface(ContestedLeasesUI, opts ++ [context_state: state])
  name = if catalog == :basic, do: "claims_basic", else: "claims_admin"

  Recording.write!("#{name}_payload", %{messages: messages})
end

IO.puts("recorded")
