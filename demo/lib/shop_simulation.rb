# frozen_string_literal: true

require "securerandom"

# Simulates the event traffic of an online shop over the last N days and
# appends it through the RailsEventStore client, so events are stored exactly
# as a real app would store them.
#
# The data has a shape worth looking at on the statistics page:
# - daily rhythm (quiet nights, lunch and evening peaks), busier weekends,
#   steady growth over the period
# - Loyalty::PointsEarned appears halfway through (a feature launch)
# - Ordering::OrderConfirmationEmailSent stops halfway, replaced by
#   Notifications::EmailSent (a deprecation)
# - a two-hour payment incident with many Payments::PaymentFailed events
# - Legacy::CheckoutStarted is stored in the first days but has no class
#   (shows up as "stored but no longer defined")
# - Payments::ChargebackReceived is defined but never published
class ShopSimulation
  # Stored under an event type that has no class in the app. The class stays
  # anonymous (a constant would name it), so the stats page does not count it
  # as defined.
  def self.legacy_checkout_started
    @legacy_checkout_started ||= Class.new(RubyEventStore::Event) { def event_type = "Legacy::CheckoutStarted" }
  end

  def initialize(event_store:, total:, days:, now: Time.now.utc, seed: 42, progress: nil)
    @event_store = event_store
    @total = total
    @days = days
    @now = now
    @start = now - days * 86_400
    @random = Random.new(seed)
    @progress = progress
    @customers = []
  end

  def call
    hours = (0...(@days * 24)).map { |i| @start + i * 3600 }
    weights = hours.map { |hour| weight(hour) }
    weight_sum = weights.sum
    written = 0

    hours.each_with_index do |hour, index|
      budget = (@total * weights[index] / weight_sum).round
      ActiveRecord::Base.transaction { written += simulate_hour(hour, budget) }
      @progress&.call(hour, written) if hour.hour == 23
    end
    written
  end

  private

  def day_index(time) = ((time - @start) / 86_400).floor

  def feature_launched?(time) = day_index(time) >= @days / 2
  def emails_migrated?(time) = day_index(time) >= @days / 2 - 1
  def legacy_checkout?(time) = day_index(time) < [@days / 3, 1].max

  def incident?(time)
    day_index(time) == (@days * 3 / 4) && (14..15).cover?(time.hour)
  end

  # Relative traffic per hour: night trough, lunch and evening peaks,
  # 25% busier weekends and 3% growth per day.
  def weight(time)
    h = time.hour + 0.5
    daily = 0.15 + Math.exp(-((h - 12.5) / 3.0)**2) + 0.9 * Math.exp(-((h - 20) / 2.2)**2)
    weekend = time.saturday? || time.sunday? ? 1.25 : 1.0
    daily * weekend * (1 + 0.03 * day_index(time))
  end

  def simulate_hour(hour, budget)
    @legacy = []
    written = 0
    written += simulate_incident(hour) if incident?(hour)
    while written + @legacy.size < budget
      written += simulate_visit(hour + @random.rand(3600))
    end
    # Kept out of the order streams: RES cannot read events without a class,
    # and the browser should still show orders.
    written + append(@legacy, "Legacy::Checkouts$#{hour.strftime('%Y-%m-%dT%H')}")
  end

  # One visit: log in (or register), browse a cart, maybe order.
  def simulate_visit(at)
    customer_id = pick_customer(at)
    written = append_customer_events(customer_id, at)

    order_id = SecureRandom.uuid
    events = []
    t = at
    @random.rand(1..5).times do
      t += @random.rand(20..240)
      events << Carts::ItemAddedToCart.new(data: { order_id: order_id, sku: "SKU-#{@random.rand(1..400)}", quantity: @random.rand(1..3) }, metadata: { timestamp: t })
    end
    if @random.rand < 0.25
      t += @random.rand(10..120)
      events << Carts::ItemRemovedFromCart.new(data: { order_id: order_id, sku: "SKU-#{@random.rand(1..400)}" }, metadata: { timestamp: t })
    end
    if legacy_checkout?(at)
      @legacy << self.class.legacy_checkout_started.new(data: { order_id: order_id }, metadata: { timestamp: t + 5 })
    end

    events.concat(order_events(order_id, customer_id, t)) if @random.rand < 0.6
    written + append(events, "Ordering::Order$#{order_id}")
  end

  def order_events(order_id, customer_id, t)
    amount = (@random.rand(5.0..250.0)).round(2)
    events = [Ordering::OrderPlaced.new(data: { order_id: order_id, customer_id: customer_id, amount: amount.to_s }, metadata: { timestamp: t += 30 })]
    email_class = emails_migrated?(t) ? Notifications::EmailSent : Ordering::OrderConfirmationEmailSent
    email_data = emails_migrated?(t) ? { template: "order_confirmation", order_id: order_id } : { order_id: order_id }
    events << email_class.new(data: email_data, metadata: { timestamp: t + 2 })

    if @random.rand < 0.04
      return events << Payments::PaymentFailed.new(data: { order_id: order_id, reason: "card_declined" }, metadata: { timestamp: t + 5 })
    end

    events << Payments::PaymentAuthorized.new(data: { order_id: order_id, amount: amount.to_s }, metadata: { timestamp: t += 5 })
    if @random.rand < 0.03
      events << Ordering::OrderCancelled.new(data: { order_id: order_id }, metadata: { timestamp: t += @random.rand(300..7200) })
      return events
    end

    events << Payments::PaymentCaptured.new(data: { order_id: order_id, amount: amount.to_s }, metadata: { timestamp: t += 60 })
    events << Loyalty::PointsEarned.new(data: { customer_id: customer_id, points: amount.floor }, metadata: { timestamp: t + 1 }) if feature_launched?(t)
    events << Shipping::PackageShipped.new(data: { order_id: order_id }, metadata: { timestamp: t += @random.rand(3_600..86_400) })
    events << Shipping::PackageDelivered.new(data: { order_id: order_id }, metadata: { timestamp: t += @random.rand(43_200..259_200) })
    if @random.rand < 0.05
      events << Payments::RefundIssued.new(data: { order_id: order_id, amount: amount.to_s }, metadata: { timestamp: t += @random.rand(86_400..432_000) })
    elsif @random.rand < 0.2
      events << Reviews::ReviewSubmitted.new(data: { order_id: order_id, stars: @random.rand(1..5) }, metadata: { timestamp: t += @random.rand(86_400..604_800) })
    end
    events
  end

  # A payment provider outage: a burst of failed payments in their own stream,
  # about 0.5-0.8% of all events per incident hour.
  def simulate_incident(hour)
    events =
      Array.new((@total * @random.rand(0.005..0.008)).round) do
        Payments::PaymentFailed.new(data: { order_id: SecureRandom.uuid, reason: "provider_timeout" }, metadata: { timestamp: hour + @random.rand(3600) })
      end
    append(events, "Payments::Incident$#{hour.strftime('%Y-%m-%dT%H')}")
  end

  def pick_customer(at)
    if @customers.empty? || @random.rand < 0.08
      id = SecureRandom.uuid
      @customers << id
      @new_customer = [id, at]
      id
    else
      @new_customer = nil
      @customers[@random.rand(@customers.size)]
    end
  end

  def append_customer_events(customer_id, at)
    events = []
    if @new_customer&.first == customer_id
      events << Accounts::CustomerRegistered.new(data: { customer_id: customer_id }, metadata: { timestamp: at - 60 })
      events << Notifications::EmailSent.new(data: { template: "welcome", customer_id: customer_id }, metadata: { timestamp: at - 55 }) if emails_migrated?(at)
    end
    events << Accounts::CustomerLoggedIn.new(data: { customer_id: customer_id }, metadata: { timestamp: at })
    append(events, "Accounts::Customer$#{customer_id}")
  end

  # Events dated in the future (e.g. deliveries of today's orders) haven't
  # happened yet, so they are dropped.
  def append(events, stream_name)
    events = events.select { |event| event.metadata[:timestamp] <= @now }
    return 0 if events.empty?

    @event_store.append(events, stream_name: stream_name)
    events.size
  end
end
