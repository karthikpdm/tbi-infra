import * as React from 'react';
import AppBar from '@mui/material/AppBar';
import Box from '@mui/material/Box';
import Toolbar from '@mui/material/Toolbar';
import IconButton from '@mui/material/IconButton';
import Typography from '@mui/material/Typography';
import MenuItem from '@mui/material/MenuItem';
import Menu from '@mui/material/Menu';
import AccountCircle from '@mui/icons-material/AccountCircle';
import { useUser } from '../../context/UserContext';
import LogoutOutlinedIcon from '@mui/icons-material/LogoutOutlined';
import RecyclingIcon from '@mui/icons-material/Recycling';
import logo from '../../assets/logo.png'
import FullScreenLoader from '../utils/FullScreenLoader';
import CloudUploadIcon from '@mui/icons-material/CloudUpload';
import { useState } from 'react';
import UploadPopover from './UploadPopover';
import { Avatar, Divider, Dialog, DialogTitle, DialogContent, DialogActions, Tooltip } from '@mui/material';
import { Button } from '@aws-amplify/ui-react';
import { RecycleBin } from '../tabs/RecycleBin';

export default function Navbar() {
  const [anchorEl, setAnchorEl] = useState<null | HTMLElement>(null);
  const [anchorEl2, setAnchorEl2] = useState<null | HTMLElement>(null);
  const [recycleBinOpen, setRecycleBinOpen] = useState(false);
  const { userInfo, signOut } = useUser()

  const isMenuOpen = Boolean(anchorEl);


  const handleProfileMenuOpen = (event: React.MouseEvent<HTMLElement>) => {
    setAnchorEl(event.currentTarget);
  };

  const handleUploadClick = (event: React.MouseEvent<HTMLElement>) => {
    setAnchorEl2(event.currentTarget)
  }

  const handleUploadClose = () => {
    setAnchorEl2(null);
  }
  
  const handleMenuClose = () => {
    setAnchorEl(null);
  };

  const menuId = 'primary-search-account-menu';
  const [signingOut, setSigningOut] = React.useState(false);
  const handleSignOut = async () => {
      try {
          if(!signOut){
              console.log('Sign Out is not available')
              return;
          }
          setSigningOut(true);
          await signOut(); 
      } catch {
          console.error("Sign out failed");
          setSigningOut(false);
      }
  };
  const renderMenu = (
    <Menu
      anchorEl={anchorEl}
      anchorOrigin={{
        vertical: 'bottom',
        horizontal: 'left',
      }}
      id={menuId}
      keepMounted
      transformOrigin={{
        vertical: 'top',
        horizontal: 'center',
      }}

      open={isMenuOpen}
      onClose={handleMenuClose}
    >
      
<Box px={2} py={1.5} display="flex" alignItems="center" gap={1.5}>
      <Avatar sx={{ bgcolor: 'hsl(190, 95%, 30%)', width: 36, height: 36 }}>
        {userInfo.user_name?.charAt(0)?.toUpperCase()}
      </Avatar>
      <Box>
        <Typography variant="subtitle2" fontWeight={600}>
          {userInfo.user_name}
          <span
              style={{
                background: "#eef2ff",
                color: "#4338ca",
                padding: "2px 8px",
                borderRadius: "999px",
                fontSize: "0.75rem",
                fontWeight: 600,
                marginLeft: '8px'
              }}
            >
              {userInfo.customRoles}
            </span>
        </Typography>
        <Typography
          variant="caption"
          color="text.secondary"
          noWrap
        >
          {userInfo.email}
        </Typography>
      </Box>
    </Box>

    <Divider />

    {/* Sign out */}
    <MenuItem
      onClick={() => {
        handleMenuClose();
        handleSignOut();
      }}
      disabled={signingOut}
      sx={{
        color: 'error.main',
        py: 1.25,
        gap: 1,
      }}
    >
      <LogoutOutlinedIcon fontSize="small" />
      <Typography variant="body2" fontWeight={500}>
        Sign out
      </Typography>
    </MenuItem>

    </Menu>
  );
  
  return (
    <Box sx={{ flexGrow: 1}}>
      <AppBar position="static" sx={{ backgroundColor: 'hsl(190, 95%, 30%)'}}>
        <Toolbar>
          <Box
            component="img"
            src={logo}
            alt="Company Logo"
            sx={{
              height: {
                xs: 50,   
                sm: 60,     
                lg: 80   
              },       
              padding: 1,
              mr: 2,             
              cursor: 'pointer'
            }}
          />
          <Typography
            variant="h4"
            component="div"
            
            sx={{ 
              whiteSpace: 'nowrap',
              overflow: 'hidden',
              textOverflow: 'ellipsis', 
              typography: {
                xs: 'h6',
                sm: 'h5',
                md: 'h4'
              }
            }}
          >
            Digital Evidence Management System
          </Typography>
          <Box sx={{ flexGrow: 1 }} />
          <Box sx={{ display: 'flex', alignItems: 'center' }}>
            <Tooltip title='Uploads'>
              <IconButton
                size="large"
                color="inherit"
                onClick={handleUploadClick}
                sx={{
                  mr: 1,
                  width: { xs: 36, sm: 42, md: 48 },
                  height: { xs: 36, sm: 42, md: 48 },
                }}
              >
                <CloudUploadIcon sx={{ fontSize: { xs: 25, sm: 27, md: 30 }}} />
              </IconButton>
            </Tooltip>
            <Tooltip title='Recycle bin'>
              <IconButton
                size="large"
                color="inherit"
                onClick={() => setRecycleBinOpen(true)}
                sx={{
                  mr: 1,
                  width: { xs: 36, sm: 42, md: 48 },
                  height: { xs: 36, sm: 42, md: 48 },
                }}
              >
                <RecyclingIcon sx={{ fontSize: { xs: 25, sm: 27, md: 30 }}} />
              </IconButton>
            </Tooltip>
            <Tooltip title='Account'>
              <IconButton
                size="large"
                edge="end"
                aria-label="account of current user"
                aria-controls={menuId}
                aria-haspopup="true"
                onClick={handleProfileMenuOpen}
                color="inherit"
                sx={{
                  width: { xs: 36, sm: 42, md: 48 },
                  height: { xs: 36, sm: 42, md: 48 },
                }}
              >
                <AccountCircle sx={{ fontSize: { xs: 28, sm: 36, md: 50 } }} />
              </IconButton>
            </Tooltip>
          </Box>
        </Toolbar>
      </AppBar>
      {renderMenu}
      <UploadPopover 
        anchorEl={anchorEl2} 
        handleUploadClose={handleUploadClose} 
      />
      {signingOut && <FullScreenLoader text="Signing out..." />}

      {/* Recycle Bin Dialog */}
      <Dialog
        open={recycleBinOpen}
        onClose={() => setRecycleBinOpen(false)}
        maxWidth="lg"
        fullWidth
      >
        <DialogTitle sx={{ fontWeight: 600, display: 'flex', alignItems: 'center', gap: 1 }}>
          <RecyclingIcon fontSize="small" />
          Recycle Bin
        </DialogTitle>
        <DialogContent>
          <RecycleBin />
        </DialogContent>
        <DialogActions>
          <Button variation="link" onClick={() => setRecycleBinOpen(false)}>
            Close
          </Button>
        </DialogActions>
      </Dialog>
    </Box>
  );
}
