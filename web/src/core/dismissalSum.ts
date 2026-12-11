export interface DismissalSum {
  left: number;
  right: number;
}

export function dismissalSum(random: () => number = Math.random, previous?: DismissalSum): DismissalSum {
  const left = 10 + Math.floor(random() * 90);
  const candidate = 10 + Math.floor(random() * 90);
  const right = previous?.left === left && previous.right === candidate
    ? (candidate === 99 ? 10 : candidate + 1)
    : candidate;
  return { left, right };
}

export function solvesSum(sum: DismissalSum, input: string): boolean {
  return /^[0-9]+$/.test(input) && Number(input) === sum.left + sum.right;
}
