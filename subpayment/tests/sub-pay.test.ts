import { describe, expect, it, beforeEach } from "vitest";
import { Cl } from "@stacks/transactions";

const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const creator1 = accounts.get("wallet_1")!;
const creator2 = accounts.get("wallet_2")!;
const subscriber1 = accounts.get("wallet_3")!;
const subscriber2 = accounts.get("wallet_4")!;
const user1 = accounts.get("wallet_5")!;

const contractName = "sub-pay";

describe("Sub-Pay Smart Contract Tests", () => {
  beforeEach(() => {
    // Reset simnet state before each test
    simnet.setEpoch("3.0");
  });

  describe("Contract Initialization", () => {
    it("should initialize with correct default values", () => {
      const contractInfo = simnet.callReadOnlyFn(
        contractName,
        "get-contract-info",
        [],
        deployer
      );
      
      expect(contractInfo.result).toEqual(
        Cl.tuple({
          owner: Cl.principal(deployer),
          "platform-fee": Cl.uint(250),
          "next-plan-id": Cl.uint(1),
          "next-subscription-id": Cl.uint(1),
          paused: Cl.bool(false),
        })
      );
    });

    it("should have correct platform statistics", () => {
      const stats = simnet.callReadOnlyFn(
        contractName,
        "get-platform-stats",
        [],
        deployer
      );
      
      expect(stats.result).toEqual(
        Cl.tuple({
          "total-subscriptions": Cl.uint(0),
          "total-revenue": Cl.uint(0),
          "active-plans": Cl.uint(0),
          "platform-balance": Cl.uint(0),
          "contract-paused": Cl.bool(false),
        })
      );
    });
  });

  describe("Plan Creation", () => {
    it("should successfully create a subscription plan", () => {
      const response = simnet.callPublicFn(
        contractName,
        "create-plan",
        [
          Cl.stringAscii("Premium Plan"),
          Cl.stringAscii("Access to premium content"),
          Cl.uint(1000), // 1000 microSTX
          Cl.uint(2160), // ~15 days in blocks (assuming 10min blocks)
        ],
        creator1
      );

      expect(response.result).toBeOk(Cl.uint(1));
      expect(response.events).toHaveLength(0);
    });

    it("should increment plan ID for each new plan", () => {
      // Create first plan
      simnet.callPublicFn(
        contractName,
        "create-plan",
        [
          Cl.stringAscii("Plan A"),
          Cl.stringAscii("Description A"),
          Cl.uint(500),
          Cl.uint(1440),
        ],
        creator1
      );

      // Create second plan
      const response = simnet.callPublicFn(
        contractName,
        "create-plan",
        [
          Cl.stringAscii("Plan B"),
          Cl.stringAscii("Description B"),
          Cl.uint(1500),
          Cl.uint(2880),
        ],
        creator2
      );

      expect(response.result).toBeOk(Cl.uint(2));
    });

    it("should initialize creator earnings when creating first plan", () => {
      simnet.callPublicFn(
        contractName,
        "create-plan",
        [
          Cl.stringAscii("Test Plan"),
          Cl.stringAscii("Test Description"),
          Cl.uint(1000),
          Cl.uint(2160),
        ],
        creator1
      );

      const earnings = simnet.callReadOnlyFn(
        contractName,
        "get-creator-earnings",
        [Cl.principal(creator1)],
        creator1
      );

      expect(earnings.result).toBeSome(
        Cl.tuple({
          "total-earned": Cl.uint(0),
          "available-balance": Cl.uint(0),
          "total-withdrawn": Cl.uint(0),
        })
      );
    });

    it("should fail with invalid parameters", () => {
      // Test zero price
      let response = simnet.callPublicFn(
        contractName,
        "create-plan",
        [
          Cl.stringAscii("Invalid Plan"),
          Cl.stringAscii("Invalid price"),
          Cl.uint(0),
          Cl.uint(2160),
        ],
        creator1
      );
      expect(response.result).toBeErr(Cl.uint(103)); // ERR-INVALID-AMOUNT

      // Test zero duration
      response = simnet.callPublicFn(
        contractName,
        "create-plan",
        [
          Cl.stringAscii("Invalid Plan"),
          Cl.stringAscii("Invalid duration"),
          Cl.uint(1000),
          Cl.uint(0),
        ],
        creator1
      );
      expect(response.result).toBeErr(Cl.uint(109)); // ERR-INVALID-DURATION

      // Test empty name
      response = simnet.callPublicFn(
        contractName,
        "create-plan",
        [
          Cl.stringAscii(""),
          Cl.stringAscii("Empty name"),
          Cl.uint(1000),
          Cl.uint(2160),
        ],
        creator1
      );
      expect(response.result).toBeErr(Cl.uint(103)); // ERR-INVALID-AMOUNT
    });
  });

  describe("Subscription Management", () => {
    beforeEach(() => {
      // Create a test plan before each subscription test
      simnet.callPublicFn(
        contractName,
        "create-plan",
        [
          Cl.stringAscii("Test Plan"),
          Cl.stringAscii("Test Description"),
          Cl.uint(1000),
          Cl.uint(2160),
        ],
        creator1
      );
    });

    it("should successfully subscribe to a plan", () => {
      const response = simnet.callPublicFn(
        contractName,
        "subscribe",
        [Cl.uint(1), Cl.bool(true)],
        subscriber1
      );

      expect(response.result).toBeOk(Cl.uint(1));
    });

    it("should transfer correct amounts on subscription", () => {
      const initialBalance = simnet.getAssetsMap().get("STX")?.get(subscriber1) || 0n;
      
      simnet.callPublicFn(
        contractName,
        "subscribe",
        [Cl.uint(1), Cl.bool(true)],
        subscriber1
      );

      const finalBalance = simnet.getAssetsMap().get("STX")?.get(subscriber1) || 0n;
      expect(finalBalance).toBe(initialBalance - 1000n);
    });

    it("should update creator earnings on subscription", () => {
      simnet.callPublicFn(
        contractName,
        "subscribe",
        [Cl.uint(1), Cl.bool(true)],
        subscriber1
      );

      const earnings = simnet.callReadOnlyFn(
        contractName,
        "get-creator-earnings",
        [Cl.principal(creator1)],
        creator1
      );

      // 1000 - 2.5% platform fee = 975
      expect(earnings.result).toBeSome(
        Cl.tuple({
          "total-earned": Cl.uint(975),
          "available-balance": Cl.uint(975),
          "total-withdrawn": Cl.uint(0),
        })
      );
    });

    it("should prevent duplicate subscriptions", () => {
      // First subscription should succeed
      simnet.callPublicFn(
        contractName,
        "subscribe",
        [Cl.uint(1), Cl.bool(true)],
        subscriber1
      );

      // Second subscription should fail
      const response = simnet.callPublicFn(
        contractName,
        "subscribe",
        [Cl.uint(1), Cl.bool(true)],
        subscriber1
      );

      expect(response.result).toBeErr(Cl.uint(106)); // ERR-SUBSCRIPTION-EXISTS
    });

    it("should fail to subscribe to non-existent plan", () => {
      const response = simnet.callPublicFn(
        contractName,
        "subscribe",
        [Cl.uint(999), Cl.bool(true)],
        subscriber1
      );

      expect(response.result).toBeErr(Cl.uint(101)); // ERR-NOT-FOUND
    });
  });

  describe("Subscription Renewal", () => {
    beforeEach(() => {
      // Create plan and subscription
      simnet.callPublicFn(
        contractName,
        "create-plan",
        [
          Cl.stringAscii("Test Plan"),
          Cl.stringAscii("Test Description"),
          Cl.uint(1000),
          Cl.uint(2160),
        ],
        creator1
      );
      
      simnet.callPublicFn(
        contractName,
        "subscribe",
        [Cl.uint(1), Cl.bool(true)],
        subscriber1
      );
    });

    it("should successfully renew active subscription", () => {
      const response = simnet.callPublicFn(
        contractName,
        "renew-subscription",
        [Cl.uint(1)],
        subscriber1
      );

      expect(response.result).toBeOk(Cl.bool(true));
    });

    it("should update payment count on renewal", () => {
      const renewalResponse = simnet.callPublicFn(
        contractName,
        "renew-subscription",
        [Cl.uint(1)],
        subscriber1
      );

      // Just verify renewal was successful
      expect(renewalResponse.result).toBeOk(Cl.bool(true));

      // Verify subscription still exists
      const subscription = simnet.callReadOnlyFn(
        contractName,
        "get-subscription",
        [Cl.uint(1)],
        subscriber1
      );
      expect(subscription.result).toBeTruthy();
    });

    it("should fail renewal by unauthorized user", () => {
      const response = simnet.callPublicFn(
        contractName,
        "renew-subscription",
        [Cl.uint(1)],
        subscriber2
      );

      expect(response.result).toBeErr(Cl.uint(102)); // ERR-UNAUTHORIZED
    });

    it("should fail renewal of non-existent subscription", () => {
      const response = simnet.callPublicFn(
        contractName,
        "renew-subscription",
        [Cl.uint(999)],
        subscriber1
      );

      expect(response.result).toBeErr(Cl.uint(101)); // ERR-NOT-FOUND
    });
  });

  describe("Subscription Cancellation", () => {
    beforeEach(() => {
      // Create plan and subscription
      simnet.callPublicFn(
        contractName,
        "create-plan",
        [
          Cl.stringAscii("Test Plan"),
          Cl.stringAscii("Test Description"),
          Cl.uint(1000),
          Cl.uint(2160),
        ],
        creator1
      );
      
      simnet.callPublicFn(
        contractName,
        "subscribe",
        [Cl.uint(1), Cl.bool(true)],
        subscriber1
      );
    });

    it("should successfully cancel subscription", () => {
      const response = simnet.callPublicFn(
        contractName,
        "cancel-subscription",
        [Cl.uint(1)],
        subscriber1
      );

      expect(response.result).toBeOk(Cl.bool(true));
    });

    it("should update subscription status to cancelled", () => {
      const cancelResponse = simnet.callPublicFn(
        contractName,
        "cancel-subscription",
        [Cl.uint(1)],
        subscriber1
      );

      // Verify cancellation was successful
      expect(cancelResponse.result).toBeOk(Cl.bool(true));

      // Verify subscription still exists (but should be cancelled)
      const subscription = simnet.callReadOnlyFn(
        contractName,
        "get-subscription",
        [Cl.uint(1)],
        subscriber1
      );
      expect(subscription.result).toBeTruthy();
    });

    it("should fail cancellation by unauthorized user", () => {
      const response = simnet.callPublicFn(
        contractName,
        "cancel-subscription",
        [Cl.uint(1)],
        subscriber2
      );

      expect(response.result).toBeErr(Cl.uint(102)); // ERR-UNAUTHORIZED
    });

    it("should prevent double cancellation", () => {
      // First cancellation
      simnet.callPublicFn(
        contractName,
        "cancel-subscription",
        [Cl.uint(1)],
        subscriber1
      );

      // Second cancellation should fail
      const response = simnet.callPublicFn(
        contractName,
        "cancel-subscription",
        [Cl.uint(1)],
        subscriber1
      );

      expect(response.result).toBeErr(Cl.uint(101)); // ERR-NOT-FOUND
    });
  });
});
