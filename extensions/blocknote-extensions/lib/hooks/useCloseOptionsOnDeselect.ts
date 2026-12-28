import { useEffect } from 'react';
import type { OptionsMenu } from './useOptionsMenu';

export function useCloseOptionsOnDeselect(isSelected:boolean, { close }:OptionsMenu):void {
  useEffect(() => {
    if (!isSelected) close();
  }, [isSelected, close]);
}
