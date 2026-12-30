import { expect, onTestFinished, vi } from 'vitest';

export interface Recording<T> {
  frames:T[];
  stop:() => void;
}

export function recordFrames<T>(sample:() => T | null):Recording<T> {
  const frames:T[] = [];
  let recording = true;

  const tick = () => {
    if (!recording) return;
    const frame = sample();
    if (frame !== null) frames.push(frame);
    requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);

  return { frames, stop: () => { recording = false; } };
}

const nextFrame = () => new Promise((resolve) => { requestAnimationFrame(resolve); });

// A ResizeObserver starts its animation only after the frame callbacks, so an element
// whose content has just changed has none yet and would pass for a still one.
export async function untilStill(element:Element):Promise<void> {
  await expect.poll(async () => {
    await nextFrame();
    await nextFrame();
    return element.getAnimations().length;
  }).toBe(0);
}

export interface HeldAnimation {
  heightAt:(progress:number) => number;
  finish:() => Promise<void>;
}

// Pauses the next animation of the element at its start, so that a test reads the
// steps it asks for rather than the frames a busy machine finds time to paint.
export function holdNextAnimation(element:Element):() => Promise<HeldAnimation> {
  let held:Animation | undefined;
  const animate = vi.spyOn(element, 'animate').mockImplementation((...args) => {
    animate.mockRestore();
    held = element.animate(...args);
    held.pause();
    return held;
  });
  onTestFinished(() => { animate.mockRestore(); });

  return async () => {
    const animation = await vi.waitFor(() => {
      if (!held) throw new Error('The element has not started an animation');
      return held;
    });

    return {
      heightAt: (progress) => {
        animation.currentTime = progress * Number(animation.effect!.getComputedTiming().duration);
        return element.getBoundingClientRect().height;
      },
      finish: async () => {
        animation.finish();
        await untilStill(element);
      },
    };
  };
}

export const ascending = (values:number[]):number[] => [...values].sort((a, b) => a - b);
export const descending = (values:number[]):number[] => [...values].sort((a, b) => b - a);
