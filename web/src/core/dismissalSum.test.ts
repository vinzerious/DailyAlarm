import { expect, test } from "vitest";
import { dismissalSum, solvesSum } from "./dismissalSum";

test("uses both ends of the two-digit range and rejects wrong answers", () => {
  const draws = [0, 0.999];
  const sum = dismissalSum(() => draws.shift() ?? 0);
  expect(sum).toEqual({ left: 10, right: 99 });
  expect(solvesSum(sum, "109")).toBe(true);
  expect(solvesSum(sum, "108")).toBe(false);
  expect(solvesSum(sum, "109x")).toBe(false);
  expect(dismissalSum(() => 0, { left: 10, right: 10 })).toEqual({ left: 10, right: 11 });
});
