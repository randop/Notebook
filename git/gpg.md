# GPG

```
ssh-keygen -t ecdsa -b 384 -C "your-email@address.ngo" -f ~/.ssh/id_ecdsa
gpg --full-gen-key
gpg --list-secret-keys --keyid-format LONG your-email@address.ngo
gpg --armor --export B3D30DE0F4D86779
git config --global user.signingkey B3D30DE0F4D86779
git config --global commit.gpgsign true
git config --global user.email your-email@address.ngo
git config --global user.name Randolph
ssh -T git@gitlab.com
chmod 400 ~/.ssh/config
git log --show-signature
```
