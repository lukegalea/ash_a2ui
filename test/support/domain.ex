defmodule AshA2ui.Test.Domain do
  @moduledoc """
  Test domain for the shared Ets-backed fixture resources.

  FROZEN CONTRACT — parallel tracks share these fixtures; extend only via an
  integration commit.
  """

  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource AshA2ui.Test.KitchenSink
    resource AshA2ui.Test.Minimal
    resource AshA2ui.Test.Paginated
    resource AshA2ui.Test.PageItem
    resource AshA2ui.Test.PageReviewItem
    resource AshA2ui.Test.Author
    resource AshA2ui.Test.Post
    resource AshA2ui.Test.Article
    resource AshA2ui.Test.Comment
    resource AshA2ui.Test.ReviewItem
    resource AshA2ui.Test.Referral
    resource AshA2ui.Test.EnumRecord
    resource AshA2ui.Test.ColumnTask
    resource AshA2ui.Test.ColumnApproval
    resource AshA2ui.Test.CaptionedTask
    resource AshA2ui.Test.Ticket
    resource AshA2ui.Test.TicketNote
    resource AshA2ui.Test.Tag
    resource AshA2ui.Test.CheckRun
    resource AshA2ui.Test.Promotion
    resource AshA2ui.Test.Owner
    resource AshA2ui.Test.ValueReceiptCase
    resource AshA2ui.Test.Clinic
    resource AshA2ui.Test.ClinicMembership
    resource AshA2ui.Test.Appointment
    resource AshA2ui.Test.Bucket
    resource AshA2ui.Test.BucketWord
    resource AshA2ui.Test.BulkProject
    resource AshA2ui.Test.BulkTask
    resource AshA2ui.Test.LeaveRequest
    resource AshA2ui.Test.BoardTask
    resource AshA2ui.Test.CountedTask
    resource AshA2ui.Test.Enrollment
    resource AshA2ui.Test.Submission
    resource AshA2ui.Test.HubContract
    resource AshA2ui.Test.HubLine
    resource AshA2ui.Test.HubRole
    resource AshA2ui.Test.TabTicket
    resource AshA2ui.Test.Finding
    resource AshA2ui.Test.Statement
    resource AshA2ui.Test.Agreement
    resource AshA2ui.Test.LockedNote
    resource AshA2ui.Test.Listing
    resource AshA2ui.Test.StatementTerm
    resource AshA2ui.Test.Payee
    resource AshA2ui.Test.Bill
    resource AshA2ui.Test.Lease
    resource AshA2ui.Test.LeaseTerm
    resource AshA2ui.Test.Dossier
    resource AshA2ui.Test.DossierLine
    resource AshA2ui.Test.DossierNote
    resource AshA2ui.Test.DossierApprover
    resource AshA2ui.Test.ExportContract
    resource AshA2ui.Test.ExportContractLine
    resource AshA2ui.Test.SecureClient
    resource AshA2ui.Test.SecureLease
    resource AshA2ui.Test.Packet
    resource AshA2ui.Test.Receipt
    resource AshA2ui.Test.Signup
    resource AshA2ui.Test.Docket
    resource AshA2ui.Test.Bulletin
    resource AshA2ui.Test.Envelope
    resource AshA2ui.Test.Sending
    resource AshA2ui.Test.Worlds.Customer
    resource AshA2ui.Test.Worlds.Note
    resource AshA2ui.Test.Worlds.Order
    resource AshA2ui.Test.WorldLinks.Client
    resource AshA2ui.Test.WorldLinks.Job
    resource AshA2ui.Test.WorldTenants.Entry
    resource AshA2ui.Test.WorldTenants.Ledger
    resource AshA2ui.Test.Part
    resource AshA2ui.Test.MarkedValue
    resource AshA2ui.Test.MarkedGrant
    resource AshA2ui.Test.MarkedLease
    resource AshA2ui.Test.MarkedResult
    resource AshA2ui.Test.MarkedExaminer
    resource AshA2ui.Test.SignedValue
    resource AshA2ui.Test.Inspection
    resource AshA2ui.Test.Asked
    resource AshA2ui.Test.MeteredBudget
    resource AshA2ui.Test.LeaseClaim
    resource AshA2ui.Test.ContestedLease
    resource AshA2ui.Test.Parcel
    resource AshA2ui.Test.WrappedCrate
    resource AshA2ui.Test.ParcelBox
    resource AshA2ui.Test.ServiceVisit
    resource AshA2ui.Test.FilledAgreement
  end
end
